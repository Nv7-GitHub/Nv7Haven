package base

import (
	"database/sql"
	"log"
	"strconv"
	"strings"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/sevcord/v2"
	"github.com/lib/pq"
)

func (b *Base) Error(ctx sevcord.Ctx, err error, config ...string) {
	if err != nil {
		ctx.Acknowledge()

		if err == sql.ErrNoRows && len(config) >= 1 {
			ctx.Respond(sevcord.NewMessage(config[0] + " " + types.RedCircle))
			return
		}

		ctx.Respond(sevcord.NewMessage("").AddEmbed(
			sevcord.NewEmbed().
				Title("Error").
				Color(15548997). // Red
				Description("```" + err.Error() + "```"),
		))
	}
}

func (b *Base) IsPlayChannel(c sevcord.Ctx) bool {
	// Check if play channel
	var cnt bool
	err := b.db.QueryRow(`SELECT $1=ANY(play) FROM config WHERE guild=$2`, c.Channel(), c.Guild()).Scan(&cnt)
	if err != nil {
		log.Println("Play channel error", err)
		return false
	}
	return cnt
}

func (b *Base) PageLength(ctx sevcord.Ctx) int {
	if b.IsPlayChannel(ctx) {
		return 30
	}
	return 10
}

func (b *Base) NameMap(items []int, guild string) (map[int]string, error) {
	var names []struct {
		ID   int    `db:"id"`
		Name string `db:"name"`
	}
	err := b.db.Select(&names, "SELECT id, name FROM elements WHERE id = ANY($1) AND guild=$2", pq.Array(items), guild)
	if err != nil {
		return nil, err
	}
	nameMap := make(map[int]string)
	for _, v := range names {
		nameMap[v.ID] = v.Name
	}
	return nameMap, nil
}

func (b *Base) GetNames(items []int, guild string) ([]string, error) {
	m, err := b.NameMap(items, guild)
	if err != nil {
		return nil, err
	}
	names := make([]string, len(items))
	for i, v := range items {
		names[i] = m[v]
	}
	return names, nil
}

func (b *Base) GetName(guild string, elem int) (string, error) {
	var name string
	err := b.db.QueryRow("SELECT name FROM elements WHERE id=$1 AND guild=$2", elem, guild).Scan(&name)
	return name, err
}

type ResolvedElem struct {
	ID    int    `db:"id"` // -1 if doesn't exist
	Name  string `db:"name"`
	Lower string `db:"lower"`
	Cont  bool   `db:"cont"`
}

func (b *Base) ResolveNames(c sevcord.Ctx, vals []string) ([]ResolvedElem, types.Resp) {
	// Get IDs of shortcuts
	ids := make([]int, len(vals))
	lowered := make([]string, len(vals))
	for i, val := range vals {
		ids[i] = -1
		lowered[i] = strings.ToLower(strings.TrimSpace(val))
		if !strings.HasPrefix(lowered[i], "#") {
			continue
		}

		var err error
		switch lowered[i] {
		case "#last":
			comb, res := b.GetCombCache(c)
			if !res.Ok {
				return nil, res
			}
			if comb.Last == 0 {
				return nil, types.Fail("You haven't combined anything!")
			}
			ids[i] = comb.Last

		case "#rand", "#random":
			err = b.db.QueryRow(`SELECT id FROM elements WHERE guild=$1 ORDER BY RANDOM() LIMIT 1`, c.Guild()).Scan(&ids[i])

		case "#randinv", "#randominv":
			err = b.db.QueryRow(`SELECT id FROM elements WHERE guild=$1 AND id=ANY(SELECT UNNEST(inv) FROM inventories WHERE guild=$1 AND "user"=$2) ORDER BY RANDOM() LIMIT 1`, c.Guild(), c.Author().User.ID).Scan(&ids[i])
			if err == sql.ErrNoRows {
				return nil, types.Fail("Your inventory is empty!")
			}

		default: // Number element
			id, convErr := strconv.ParseInt(lowered[i][1:], 10, 32)
			if convErr == nil {
				ids[i] = int(id)
			}
		}
		if err != nil {
			return nil, types.Error(err)
		}
	}

	// Get elements
	var found []ResolvedElem
	err := b.db.Select(&found, `SELECT id, name, LOWER(name) lower, COALESCE(id=ANY((SELECT inv FROM inventories WHERE guild=$1 AND "user"=$2)::int[]), false) cont FROM elements WHERE guild=$1 AND (id=ANY($3) OR LOWER(name)=ANY($4)) ORDER BY id`, c.Guild(), c.Author().User.ID, pq.Array(ids), pq.Array(lowered))
	if err != nil {
		return nil, types.Error(err)
	}
	idMap := make(map[int]ResolvedElem, len(found))
	nameMap := make(map[string]ResolvedElem, len(found))
	for _, v := range found {
		idMap[v.ID] = v
		old, exists := nameMap[v.Lower]
		if !exists || (v.Cont && !old.Cont) { // If multiple have the same name, use one you have
			nameMap[v.Lower] = v
		}
	}

	// Match
	out := make([]ResolvedElem, len(vals))
	for i, val := range vals {
		v, exists := idMap[ids[i]]
		if !exists {
			v, exists = nameMap[lowered[i]]
		}
		if !exists {
			v = ResolvedElem{ID: -1, Name: strings.TrimSpace(val)}
		}
		out[i] = v
	}
	return out, types.Ok()
}

func (b *Base) ResolveName(c sevcord.Ctx, val string) (ResolvedElem, types.Resp) {
	elems, res := b.ResolveNames(c, []string{val})
	if !res.Ok {
		return ResolvedElem{}, res
	}
	return elems[0], res
}
