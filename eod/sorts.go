package eod

import (
	"slices"
	"strings"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/sevcord/v2"
)

func (b *Bot) getElementId(c sevcord.Ctx, val string) (int64, bool) {
	elem, res := b.base.ResolveName(c, val)
	if !res.Ok {
		c.Respond(res.Response())
		return 0, false
	}
	if elem.ID == -1 {
		c.Respond(sevcord.NewMessage("Element **" + elem.Name + "** doesn't exist! " + types.RedCircle))
		return 0, false
	}
	return int64(elem.ID), true
}
func (b *Bot) getElementIds(c sevcord.Ctx, vals []string) ([]int64, bool) {
	elems, res := b.base.ResolveNames(c, vals)
	if !res.Ok {
		c.Respond(res.Response())
		return nil, false
	}

	var ids []int64
	var invalid []string
	for _, v := range elems {
		if v.ID != -1 {
			ids = append(ids, int64(v.ID))
		} else if !slices.Contains(invalid, "**"+v.Name+"**") {
			invalid = append(invalid, "**"+v.Name+"**")
		}
	}
	if len(invalid) == 1 {
		c.Respond(sevcord.NewMessage("Element " + invalid[0] + " doesn't exist! " + types.RedCircle))
		return nil, false
	} else if len(invalid) > 1 {
		c.Respond(sevcord.NewMessage(makeListResp("Elements", "and", " don't exist!", invalid)))
		return nil, false
	}
	return ids, true
}
func makeListResp(start, join, end string, vals []string) string {

	if len(vals) > 1 {
		var strbuilder strings.Builder
		endstr := false
		strbuilder.WriteString(start + " ")
		for i := 0; i < len(vals); i++ {
			checkstr := join + " " + vals[i] + end + " " + types.RedCircle
			if strbuilder.Len() >= 1850 {
				strbuilder.WriteString(checkstr)
				endstr = true
			} else if i == len(vals)-1 {
				strbuilder.WriteString(join + " " + vals[i])
			} else {
				strbuilder.WriteString(vals[i])
				if len(vals) > 2 && i < len(vals)-2 {
					strbuilder.WriteString(", ")
				} else {
					strbuilder.WriteString(" ")
				}

			}
			//discord caps at 2000 so stop before that
			if endstr {
				return strbuilder.String()
			}

		}

		strbuilder.WriteString(end + " " + types.RedCircle)
		return strbuilder.String()
	}
	return ""
}
func getSort(input string) string {

	switch strings.TrimSpace(strings.ToLower(input)) {
	case "creator":
		return "creator"
	case "name":
		return "name"
	case "id":
		return "id"
	case "created on", "createdon":
		return "createdon"
	case "treesize", "tree size":
		return "treesize"
	case "length", "len":
		return "length"
	case "found":
		return "found"
	default:
		return "id"
	}
}
func getLbSort(input string) string {
	switch input {
	case "made":
		return "made"
	case "imaged", "img":
		return "img"
	case "votes", "voted":
		return "votes"
	case "signed":
		return "signed"
	case "colored", "colour", "coloured", "color":
		return "color"
	case "catsigned":
		return "catsigned"
	case "catimg", "catimage":
		return "catimg"
	case "catcolor":
		return "catcolor"
	case "querysigned":
		return "querysigned"
	case "queryimage", "queryimg":
		return "queryimg"
	case "querycolor":
		return "querycolor"
	case "found", "":
		return "found"
	default:
		return "found"
	}
}
