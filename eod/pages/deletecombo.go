package pages

import (
	"crypto/md5"
	"fmt"
	"math"
	"strconv"
	"strings"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/Nv7Haven/eod/util"
	"github.com/Nv7-Github/sevcord/v2"
	"github.com/dustin/go-humanize"
)

const deleteComboLength = 10
const maxOptionLength = 100
const maxComboLength = 300 // So that a page fits in an embed

// Params: prevnext|user|elem|page
func (p *Pages) DeleteComboHandler(c sevcord.Ctx, params string) {
	parts := strings.Split(params, "|")
	if c.Author().User.ID != parts[1] {
		c.Respond(sevcord.NewMessage("You are not authorized! " + types.RedCircle))
		return
	}
	elem, _ := strconv.Atoi(parts[2])

	// Get combos
	combos, deletable, err := p.base.DeletableCombos(elem, c.Guild())
	if err != nil {
		p.base.Error(c, err)
		return
	}
	if len(combos) == 0 {
		c.Respond(sevcord.NewMessage("Element has no combos! " + types.RedCircle))
		return
	}
	cnt := len(combos)
	pagecnt := int(math.Ceil(float64(cnt) / deleteComboLength))

	// Apply page
	page, _ := strconv.Atoi(parts[3])
	page = ApplyPage(parts[0], page, pagecnt)
	start := page * deleteComboLength
	end := util.Min(start+deleteComboLength, cnt)

	// Get names
	ids := []int{elem}
	for _, comb := range combos[start:end] {
		ids = append(ids, util.Map(comb.Els, func(a int32) int { return int(a) })...)
	}
	names, err := p.base.NameMap(ids, c.Guild())
	if err != nil {
		p.base.Error(c, err)
		return
	}

	// Create
	desc := &strings.Builder{}
	sel := sevcord.NewSelect("Select a combo to delete", "deletecombo", fmt.Sprintf("%s|%d", parts[1], elem))
	for i := start; i < end; i++ {
		name := strings.Join(util.Map(combos[i].Els, func(a int32) string { return names[int(a)] }), " + ")
		name = util.Shorten(name, maxComboLength)
		if name == "" {
			name = "No elements"
		}
		if !deletable[i] {
			fmt.Fprintf(desc, "%d. %s %s\n", i+1, name, types.NoCheck)
			continue
		}
		fmt.Fprintf(desc, "%d. %s\n", i+1, name)

		// Add option
		val, err := combos[i].Els.Value()
		if err != nil {
			p.base.Error(c, err)
			return
		}
		sel.Option(sevcord.NewSelectOption(util.Shorten(fmt.Sprintf("%d. %s", i+1, name), maxOptionLength), "", fmt.Sprintf("%x", md5.Sum([]byte(val.(string))))).
			WithEmoji(sevcord.ComponentEmojiDefault([]rune("🗑️")[0]))) // Needs emoji, discordgo sends an empty one otherwise
	}
	for i := start; i < end; i++ {
		if !deletable[i] {
			fmt.Fprintf(desc, "\n%s Can't be deleted, **%s** couldn't be made without needing itself", types.NoCheck, names[elem])
			break
		}
	}
	embed := sevcord.NewEmbed().
		Title(fmt.Sprintf("Delete Combos of %s (%s)", names[elem], humanize.Comma(int64(cnt)))).
		Description(desc.String()).
		Footer(fmt.Sprintf("Page %d/%d • Element #%d", page+1, pagecnt, elem), "").
		Color(15548997) // Red
	msg := sevcord.NewMessage("").AddEmbed(embed)
	if len(sel.Options) > 0 {
		msg = msg.AddComponentRow(sel)
	}
	if pagecnt > 1 {
		msg = msg.AddComponentRow(PageSwitchBtns("deletecombo", fmt.Sprintf("%s|%d|%d", parts[1], elem, page))...)
	}
	c.Respond(msg)
}

func (p *Pages) DeleteCombo(c sevcord.Ctx, opts []any) {
	c.Acknowledge()
	p.DeleteComboHandler(c, fmt.Sprintf("next|%s|%d|-1", c.Author().User.ID, opts[0].(int64)))
}
