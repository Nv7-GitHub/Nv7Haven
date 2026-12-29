package elements

import (
	"log"
	"strconv"
	"strings"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/sevcord/v2"
)

func (e *Elements) Autocomplete(c sevcord.Ctx, val any) []sevcord.Choice {
	name := val.(string)
	if strings.HasPrefix(strings.TrimSpace(name), "#") {
		elem, ok := e.base.ResolveName(c, name)
		if !ok.Ok {
			return nil
		}
		name = elem.Name
	}
	var res []types.Element
	err := e.db.Select(&res, "SELECT id, name FROM elements WHERE guild=$1 AND name ILIKE $2 || '%' ORDER BY similarity(name, $2) DESC, id LIMIT 25", c.Guild(), name)
	if err != nil {
		log.Println("autocomplete error", err)
		return nil
	}
	choices := make([]sevcord.Choice, len(res))
	for i, v := range res {
		choices[i] = sevcord.NewChoice(v.Name, strconv.Itoa(v.ID))
	}
	return choices
}

func (e *Elements) AutocompleteName(ctx sevcord.Ctx, val any) []sevcord.Choice {
	var res []types.Element
	err := e.db.Select(&res, "SELECT name FROM elements WHERE guild=$1 AND name ILIKE $2 || '%' ORDER BY similarity(name, $2) DESC, name LIMIT 25", ctx.Guild(), val.(string))
	if err != nil {
		log.Println("autocomplete error", err)
		return nil
	}
	choices := make([]sevcord.Choice, len(res))
	for i, v := range res {
		choices[i] = sevcord.NewChoice(v.Name, v.Name)
	}
	return choices
}
