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

func (b *Base) ResolveName(c sevcord.Ctx, val string) (string, types.Resp) {
	// Check if shortcut
	short := strings.ToLower(strings.TrimSpace(val))
	if !strings.HasPrefix(short, "#") {
		return val, types.Ok()
	}

	// Get name
	var name string
	var err error
	switch short {
	case "#last":
		comb, res := b.GetCombCache(c)
		if !res.Ok {
			return "", res
		}
		if comb.Last == 0 {
			return "", types.Fail("You haven't combined anything!")
		}
		name, err = b.GetName(c.Guild(), comb.Last)

	case "#rand", "#random":
		err = b.db.QueryRow(`SELECT name FROM elements WHERE guild=$1 ORDER BY RANDOM() LIMIT 1`, c.Guild()).Scan(&name)

	case "#randinv", "#randominv":
		err = b.db.QueryRow(`SELECT name FROM elements WHERE guild=$1 AND id=ANY(SELECT UNNEST(inv) FROM inventories WHERE guild=$1 AND "user"=$2) ORDER BY RANDOM() LIMIT 1`, c.Guild(), c.Author().User.ID).Scan(&name)
		if err == sql.ErrNoRows {
			return "", types.Fail("Your inventory is empty!")
		}

	default: // Number element
		id, convErr := strconv.ParseInt(short[1:], 10, 32)
		if convErr != nil {
			return val, types.Ok()
		}
		name, err = b.GetName(c.Guild(), int(id))
		if err == sql.ErrNoRows {
			return val, types.Ok()
		}
	}
	if err != nil {
		return "", types.Error(err)
	}
	return name, types.Ok()
}
