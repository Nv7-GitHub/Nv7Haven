package elements

import (
	"database/sql"
	"fmt"
	"slices"
	"sort"
	"strings"

	"github.com/Nv7-Github/Nv7Haven/eod/base"
	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/sevcord/v2"
	"github.com/lib/pq"
)

const suggestCmdId = "1041173178912878662"

func makeListResp(start, join, end string, vals []string) string {
	if len(vals) == 2 {
		return fmt.Sprintf("%s %s %s %s%s %s", start, vals[0], join, vals[1], end, types.RedCircle)
	} else if len(vals) > 2 {
		return fmt.Sprintf("%s %s, %s %s%s %s", start, strings.Join(vals[:len(vals)-1], ", "), join, vals[len(vals)-1], end, types.RedCircle)
	}
	return ""
}

func (e *Elements) Combine(c sevcord.Ctx, elemVals []string) {
	c.Acknowledge()
	e.base.IncrementCommandStat(c, "combine")

	// Get multipliers
	total := 0
	vals := make([]string, len(elemVals))
	cnts := make([]int, len(elemVals))
	for i, v := range elemVals {
		cnts[i], vals[i], _ = base.SplitMultiplier(v)
		if cnts[i] < 1 {
			c.Respond(sevcord.NewMessage("Invalid number of repeats! " + types.RedCircle))
			return
		}
		if cnts[i] > types.MaxComboLength-total {
			c.Respond(sevcord.NewMessage(fmt.Sprintf("You can only combine up to %d elements! "+types.RedCircle, types.MaxComboLength)))
			return
		}
		total += cnts[i]
	}
	if total < 2 {
		c.Respond(sevcord.NewMessage("You need to combine at least 2 elements! " + types.RedCircle))
		return
	}

	// Get elements
	elems, res := e.base.ResolveNames(c, vals)
	if !res.Ok {
		c.Respond(res.Response())
		return
	}
	items := make([]int, 0, total)
	dontExist := make([]string, 0)
	dontHave := make([]string, 0)
	for i, v := range elems {
		name := "**" + v.Name + "**"
		if v.ID == -1 {
			if !slices.Contains(dontExist, name) {
				dontExist = append(dontExist, name)
			}
		} else if !v.Cont && !slices.Contains(dontHave, name) {
			dontHave = append(dontHave, name)
		}
		for j := 0; j < cnts[i]; j++ {
			items = append(items, v.ID)
		}
	}
	sort.Ints(items)

	if len(dontExist) == 1 {
		c.Respond(sevcord.NewMessage(fmt.Sprintf("Element %s doesn't exist! %s", dontExist[0], types.RedCircle)))
		return
	} else if len(dontExist) > 1 {
		c.Respond(sevcord.NewMessage(makeListResp("Elements", "and", " don't exist!", dontExist)))
		return
	}

	if len(dontHave) == 1 {
		c.Respond(sevcord.NewMessage(fmt.Sprintf("You don't have **%s**! %s", dontHave[0], types.RedCircle)))
		return
	} else if len(dontHave) > 1 {
		c.Respond(sevcord.NewMessage(makeListResp("You don't have", "or", "!", dontHave)))
		return
	}

	// Save combcache
	e.base.SaveCombCache(c, types.CombCache{Elements: items, Result: -1})

	// Query
	var result int
	err := e.db.QueryRow(`SELECT result FROM combos WHERE guild=$1 AND els=$2`, c.Guild(), pq.Array(items)).Scan(&result)
	if err != nil {
		if err == sql.ErrNoRows {
			c.Respond(sevcord.NewMessage(fmt.Sprintf("That combination doesn't exist! %s\n\tSuggest a result using </suggest:%s>", types.RedCircle, suggestCmdId)))
			return
		}

		e.base.Error(c, err)
		return
	}
	e.base.SaveCombCache(c, types.CombCache{Elements: items, Result: result})

	// Check if in inv & get element
	var cont bool
	err = e.db.QueryRow(`SELECT $3=ANY(inv) cont FROM inventories WHERE guild=$1 AND "user"=$2`, c.Guild(), c.Author().User.ID, result).Scan(&cont)
	if err != nil {
		e.base.Error(c, err)
		return
	}
	var name string
	err = e.db.QueryRow(`SELECT name FROM elements WHERE guild=$1 AND id=$2`, c.Guild(), result).Scan(&name)
	if err != nil {
		e.base.Error(c, err)
		return
	}

	// Show result
	if cont {
		c.Respond(sevcord.NewMessage(fmt.Sprintf("You made **%s**, but already have it. 🔵", name)))
	} else {
		// Add to inv
		_, err := e.db.Exec(`UPDATE inventories SET inv=array_append(inv, $3) WHERE guild=$1 AND "user"=$2`, c.Guild(), c.Author().User.ID, result)
		if err != nil {
			e.base.Error(c, err)
			return
		}
		c.Respond(sevcord.NewMessage(fmt.Sprintf("You made **%s** 🆕", name)))
	}
}
