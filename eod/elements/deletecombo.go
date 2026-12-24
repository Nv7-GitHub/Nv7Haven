package elements

import (
	"strconv"
	"strings"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/Nv7Haven/eod/util"
	"github.com/Nv7-Github/sevcord/v2"
)

// Format: user|elem
func (e *Elements) DeleteComboHandler(c sevcord.Ctx, params string, opts []string) {
	c.Acknowledge()

	parts := strings.Split(params, "|")
	if c.Author().User.ID != parts[0] {
		c.Respond(sevcord.NewMessage("You are not authorized! " + types.RedCircle))
		return
	}
	id, err := strconv.Atoi(parts[1])
	if err != nil {
		e.base.Error(c, err)
		return
	}

	// Delete
	els, res := e.polls.DeleteCombo(id, opts[0], c.Guild())
	if !res.Ok {
		c.Respond(res.Response())
		return
	}

	// Respond
	names, err := e.base.GetNames(append(util.Map(els, func(a int32) int { return int(a) }), id), c.Guild())
	if err != nil {
		e.base.Error(c, err)
		return
	}
	c.Respond(sevcord.NewMessage("Deleted combo **" + strings.Join(names[:len(els)], " + ") + " = " + names[len(els)] + "**! 🗑️"))
}
