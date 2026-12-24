package polls

import (
	"database/sql"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/Nv7Haven/eod/util"
	"github.com/jmoiron/sqlx"
	"github.com/lib/pq"
)

func (e *Polls) elemCreate(p *types.Poll, news func(string)) (err error) {
	lock := e.base.CreateLock(p.Guild)
	lock.Lock()
	defer lock.Unlock()

	els := util.Map(p.Data["els"].([]any), func(a any) int { return int(a.(float64)) })
	_, exists := p.Data["result"].(float64)

	// Check if combo has result
	var cmbexists bool
	err = e.db.QueryRow(`SELECT EXISTS(SELECT 1 FROM combos WHERE els=$1 AND guild=$2)`, pq.Array(els), p.Guild).Scan(&cmbexists)
	if err != nil {
		return err
	}
	if cmbexists {
		return errors.New("already has result")
	}

	// Check if name already exists
	if !exists {
		var nameid int
		err = e.db.QueryRow(`SELECT id FROM elements WHERE LOWER(name)=$1 AND guild=$2`, strings.ToLower(p.Data["result"].(string)), p.Guild).Scan(&nameid)
		if err != nil && err != sql.ErrNoRows {
			return err
		}
		if err == nil {
			exists = true
			p.Data["result"] = float64(nameid)
		}
	}

	// Make tx
	var tx *sqlx.Tx
	tx, err = e.db.Beginx()
	if err != nil {
		return
	}
	defer func() {
		if err != nil && tx != nil {
			tx.Rollback()
		}
	}()

	// Create elem if not exists
	var id int
	var combid int // ID of combo if elem exists for news
	var name string
	var better bool // If combo is better than current parents
	if !exists {
		// Get id
		err = tx.QueryRow(`SELECT MAX(id) FROM elements WHERE guild=$1`, p.Guild).Scan(&id)
		if err != nil {
			return
		}
		id++

		// Get parents
		var parents []types.Element
		err = tx.Select(&parents, `SELECT id, color FROM elements WHERE id=ANY($1) AND guild=$2`, pq.Array(els), p.Guild)
		if err != nil {
			return
		}

		// Calc color
		counts := make(map[int]int)
		for _, el := range els {
			counts[el]++
		}
		var r, g, b int
		for _, parent := range parents {
			cnt := counts[parent.ID]
			r += (parent.Color >> 16 & 0xFF) * cnt
			g += (parent.Color >> 8 & 0xFF) * cnt
			b += (parent.Color & 0xFF) * cnt
		}
		col := (r/len(els))<<16 | (g/len(els))<<8 | b/len(els)

		// Calc treesize
		var treeSize int
		err = tx.QueryRow(`WITH RECURSIVE parents(els, id) AS (
			VALUES($2::integer[], -1)
	 	UNION
			(SELECT b.parents els, b.id id FROM elements b INNER JOIN parents p ON b.id=ANY(p.els) where guild=$1)
	 	) SELECT COUNT(*) FROM parents`, p.Guild, pq.Array(els)).Scan(&treeSize)
		if err != nil {
			return
		}

		// Create element
		el := types.Element{
			ID:        id,
			Guild:     p.Guild,
			Name:      p.Data["result"].(string),
			Color:     col,
			Creator:   p.Creator,
			Comment:   types.DefaultMark,
			CreatedOn: time.Now(),
			Parents:   pq.Int32Array(util.Map(els, func(a int) int32 { return int32(a) })),
			TreeSize:  treeSize,
		}
		name = el.Name

		// Insert element
		_, err = tx.NamedExec(`INSERT INTO elements (id, guild, name, image, color, comment, creator, createdon, commenter, colorer, imager, parents, treesize) VALUES (:id, :guild, :name, :image, :color, :comment, :creator, :createdon, :commenter, :colorer, :imager, :parents, :treesize)`, el)
		if err != nil {
			return
		}
	} else {
		id = int(p.Data["result"].(float64))

		// Combo ID
		err = tx.QueryRow(`SELECT COUNT(*) FROM combos WHERE guild=$1`, p.Guild).Scan(&combid)
		if err != nil {
			return
		}
		combid++

		// Get name
		err = tx.QueryRow(`SELECT name FROM elements WHERE id=$1 AND guild=$2`, id, p.Guild).Scan(&name)
		if err != nil {
			return
		}

		// Check if need to update trees
		better, err = e.base.CheckCombo(tx, id, els, p.Guild)
		if err != nil {
			return
		}
	}

	// Create combo
	_, err = tx.Exec(`INSERT INTO combos (guild, els, result, createdon) VALUES ($1, $2, $3, $4)`, p.Guild, pq.Array(els), id, time.Now())
	if err != nil {
		return
	}

	// Update trees
	if better {
		_, err = e.base.RecalcTree(tx, id, p.Guild)
		if err != nil {
			return
		}
	}

	// Commit
	err = tx.Commit()
	tx = nil
	if err != nil {
		return
	}

	// Add to creator's inv if not already in it
	var cont bool
	err = e.db.QueryRow(`SELECT $3=ANY(inv) FROM inventories WHERE guild=$1 AND "user"=$2`, p.Guild, p.Creator, id).Scan(&cont)
	if err != nil {
		return
	}
	if !cont {
		_, err = e.db.Exec(`UPDATE inventories SET inv=array_append(inv, $3) WHERE guild=$1 AND "user"=$2`, p.Guild, p.Creator, id)
		if err != nil {
			return
		}
	}

	// Message
	if exists {
		news(fmt.Sprintf("🆕 Combination - **%s** %s - Combination **#%d**", name, e.pollContextMsg(p), combid))
	} else {
		news(fmt.Sprintf("🆕 Element - **%s** %s - Element **#%d**", name, e.pollContextMsg(p), id))
	}
	return
}
