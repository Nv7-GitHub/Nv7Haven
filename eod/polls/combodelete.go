package polls

import (
	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/jmoiron/sqlx"
	"github.com/lib/pq"
)

// DeleteCombo deletes a combo by the md5 of its elements & updates trees
func (e *Polls) DeleteCombo(id int, hash string, guild string) (els pq.Int32Array, res types.Resp) {
	lock := e.base.CreateLock(guild)
	lock.Lock()
	defer lock.Unlock()

	// Make tx
	var tx *sqlx.Tx
	tx, err := e.db.Beginx()
	if err != nil {
		return nil, types.Error(err)
	}
	defer tx.Rollback() // Does nothing if committed

	// Get combo
	var combos []pq.Int32Array
	err = tx.Select(&combos, `DELETE FROM combos WHERE result=$1 AND guild=$2 AND md5(els::text)=$3 RETURNING els`, id, guild, hash)
	if err != nil {
		return nil, types.Error(err)
	}
	if len(combos) == 0 {
		return nil, types.Fail("Combo doesn't exist!")
	}
	els = combos[0]

	// Update trees
	ok, err := e.base.RecalcTree(tx, id, guild)
	if err != nil {
		return nil, types.Error(err)
	}
	if !ok {
		return nil, types.Fail("Element can't be made without this combo!")
	}

	// Commit
	err = tx.Commit()
	if err != nil {
		return nil, types.Error(err)
	}
	return els, types.Ok()
}
