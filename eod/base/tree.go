package base

import (
	"math"
	"slices"

	"github.com/jmoiron/sqlx"
	"github.com/lib/pq"
)

// Proofs that this keeps the lowest layers, right tree sizes, and no loops are in eod/proofs/Tree.lean

const starterCnt = 4

type TreeCombo struct {
	Els    pq.Int32Array `db:"els"`
	Result int32         `db:"result"`
}

type treeElement struct {
	ID       int32         `db:"id"`
	Parents  pq.Int32Array `db:"parents"`
	TreeSize int           `db:"treesize"`
}

func isStarter(id int32) bool {
	return id >= 1 && id <= starterCnt
}

// CheckCombo checks if els makes a better tree for an element (less layers, then smaller size)
func (b *Base) CheckCombo(tx *sqlx.Tx, id int, els []int, guild string) (bool, error) {
	var tree []treeElement
	err := tx.Select(&tree, `WITH RECURSIVE parents(els, id) AS (
			(SELECT parents els, id FROM elements WHERE id=ANY($2) AND guild=$1)
	 	UNION
			(SELECT b.parents els, b.id id FROM elements b INNER JOIN parents p ON b.id=ANY(p.els) where guild=$1)
	 	) SELECT id, els parents FROM parents WHERE (SELECT result FROM combos WHERE guild=$1 AND combos.els=parents.els)=id`, guild, pq.Array(append([]int{id}, els...)))
	if err != nil {
		return false, err
	}
	parents := make(map[int32]pq.Int32Array, len(tree))
	for _, el := range tree {
		parents[el.ID] = el.Parents
	}

	// Get layers, elements that can't be made might have parents that aren't a combo so those aren't in tree
	const noLayer = math.MaxInt32
	layers := make(map[int32]int, len(tree))
	var layer func(id int32) int
	comboLayer := func(els []int32) int {
		out := 0
		for _, el := range els {
			out = max(out, layer(el))
		}
		if len(els) == 0 || out == noLayer {
			return noLayer
		}
		return out + 1
	}
	layer = func(id int32) int {
		if isStarter(id) {
			return 0
		}
		v, exists := layers[id]
		if exists {
			return v
		}
		layers[id] = noLayer // In case there is a loop
		layers[id] = comboLayer(parents[id])
		return layers[id]
	}
	combo := make([]int32, len(els))
	for i, el := range els {
		combo[i] = int32(el)
	}
	curr := layer(int32(id))
	new := comboLayer(combo)
	if new != curr || new == noLayer {
		return new < curr, nil
	}

	// Same layer, check size
	size := func(els []int32) int {
		done := make(map[int32]struct{})
		var add func(els []int32)
		add = func(els []int32) {
			for _, el := range els {
				_, exists := done[el]
				if !exists {
					done[el] = struct{}{}
					add(parents[el])
				}
			}
		}
		add(els)
		return len(done)
	}
	return size(combo) < size(parents[int32(id)]), nil
}

// Gets the layer of every element (-1 if it can't be made) and the elements in order of layer, skip is an element to ignore the combos of
func treeLayers(combos []TreeCombo, maxid int32, skip int32) ([]int32, []int32) {
	// Get which combos each element is used in
	start := make([]int32, maxid+2)
	missing := make([]int32, len(combos))
	for i, comb := range combos {
		if comb.Result == skip {
			continue
		}
		missing[i] = int32(len(comb.Els))
		for _, el := range comb.Els {
			start[el+1]++
		}
	}
	for i := 1; i < len(start); i++ {
		start[i] += start[i-1]
	}
	uses := make([]int32, start[len(start)-1])
	pos := slices.Clone(start)
	for i, comb := range combos {
		if comb.Result == skip {
			continue
		}
		for _, el := range comb.Els {
			uses[pos[el]] = int32(i)
			pos[el]++
		}
	}

	// Go through in order of layer
	layers := make([]int32, maxid+1)
	for i := range layers {
		layers[i] = -1
	}
	var order []int32
	for i := int32(1); i <= starterCnt; i++ {
		layers[i] = 0
		order = append(order, i)
	}
	for i := 0; i < len(order); i++ {
		el := order[i]
		for _, comb := range uses[start[el]:start[el+1]] {
			missing[comb]--
			res := combos[comb].Result
			if missing[comb] == 0 && layers[res] == -1 {
				layers[res] = layers[el] + 1
				order = append(order, res)
			}
		}
	}
	return layers, order
}

func getCombos(db sqlx.Queryer, guild string) ([]TreeCombo, int32, error) {
	var combos []TreeCombo
	err := sqlx.Select(db, &combos, `SELECT els, result FROM combos WHERE guild=$1`, guild)
	maxid := int32(starterCnt)
	for _, comb := range combos {
		maxid = max(maxid, comb.Result)
		for _, el := range comb.Els {
			maxid = max(maxid, el)
		}
	}
	return combos, maxid, err
}

// DeletableCombos gets the combos of an element and whether it can still be made without each one
func (b *Base) DeletableCombos(id int, guild string) ([]TreeCombo, []bool, error) {
	combos, maxid, err := getCombos(b.db, guild)
	if err != nil {
		return nil, nil, err
	}

	// Check which don't need the element itself
	layers, _ := treeLayers(combos, maxid, int32(id))
	var res []TreeCombo
	for _, comb := range combos {
		if comb.Result == int32(id) {
			res = append(res, comb)
		}
	}
	slices.SortFunc(res, func(a, b TreeCombo) int { return slices.Compare(a.Els, b.Els) })
	valid := make([]bool, len(res))
	validcnt := 0
	for i, comb := range res {
		valid[i] = len(comb.Els) > 0 && !slices.ContainsFunc(comb.Els, func(el int32) bool { return layers[el] == -1 })
		if valid[i] {
			validcnt++
		}
	}

	// Need another valid combo
	deletable := make([]bool, len(res))
	for i := range res {
		deletable[i] = isStarter(int32(id)) || validcnt > 1 || (validcnt == 1 && !valid[i])
	}
	return res, deletable, nil
}

// RecalcTree updates the parents & tree sizes of a guild after the combos of an element changed, returns false if the element can't be made anymore
func (b *Base) RecalcTree(tx *sqlx.Tx, id int, guild string) (bool, error) {
	combos, maxid, err := getCombos(tx, guild)
	if err != nil {
		return false, err
	}
	var elements []treeElement
	err = tx.Select(&elements, `SELECT id, parents, treesize FROM elements WHERE guild=$1`, guild)
	if err != nil {
		return false, err
	}
	for _, el := range elements {
		maxid = max(maxid, el.ID)
		for _, par := range el.Parents {
			maxid = max(maxid, par)
		}
	}
	els := make([]treeElement, maxid+1)
	for _, el := range elements {
		els[el.ID] = el
	}

	// Get layers
	layers, order := treeLayers(combos, maxid, -1)
	if id > int(maxid) || layers[id] == -1 {
		return false, nil
	}

	// Get combos that are in the lowest layer of each element
	lowest := make([][]pq.Int32Array, maxid+1)
	for _, comb := range combos {
		if len(comb.Els) == 0 || isStarter(comb.Result) {
			continue
		}
		layer := int32(0)
		for _, el := range comb.Els {
			if layers[el] == -1 {
				layer = -1
				break
			}
			layer = max(layer, layers[el])
		}
		if layer != -1 && layer+1 == layers[comb.Result] {
			lowest[comb.Result] = append(lowest[comb.Result], comb.Els)
		}
	}

	// Update parents, only if not in the lowest layer anymore
	counted := make([]int32, maxid+1) // counted[id] == run means already counted in this run
	run := int32(0)
	var count func(combo []int32) int
	count = func(combo []int32) int {
		size := 0
		for _, el := range combo {
			if counted[el] != run {
				counted[el] = run
				size += 1 + count(els[el].Parents)
			}
		}
		return size
	}
	moved := make([]bool, maxid+1)
	for _, el := range order {
		if isStarter(el) {
			continue
		}
		old := els[el].Parents
		keep := slices.ContainsFunc(lowest[el], func(combo pq.Int32Array) bool { return slices.Equal(combo, old) })
		if keep && el != int32(id) {
			continue
		}

		// Get smallest tree, keep parents if tied
		best := lowest[el][0]
		if keep {
			best = old
		}
		if len(lowest[el]) > 1 {
			run++
			size := count(best)
			for _, combo := range lowest[el] {
				run++
				combosize := count(combo)
				if combosize < size {
					best = combo
					size = combosize
				}
			}
		}
		els[el].Parents = best
		moved[el] = !slices.Equal(best, old)
	}

	// Calc tree sizes
	sizes := treeSizes(els, layers, order)

	// Save
	var ids, newsizes []int32
	var parents []string
	for _, el := range elements {
		if !moved[el.ID] && sizes[el.ID] == el.TreeSize {
			continue
		}
		val, err := els[el.ID].Parents.Value()
		if err != nil {
			return false, err
		}
		ids = append(ids, el.ID)
		newsizes = append(newsizes, int32(sizes[el.ID]))
		parents = append(parents, val.(string))
	}
	if len(ids) == 0 {
		return true, nil
	}
	_, err = tx.Exec(`UPDATE elements SET parents=u.parents::integer[], treesize=u.treesize FROM UNNEST($2::integer[], $3::text[], $4::integer[]) u(id, parents, treesize) WHERE elements.id=u.id AND guild=$1`, guild, pq.Array(ids), pq.Array(parents), pq.Array(newsizes))
	return true, err
}

// Gets the tree size of every element, goes to elements from their biggest parent so only the rest of the tree needs to be counted
func treeSizes(els []treeElement, layers []int32, order []int32) []int {
	children := make([][]int32, len(els))
	for _, el := range order {
		if isStarter(el) {
			continue
		}
		biggest := els[el].Parents[0]
		for _, par := range els[el].Parents {
			if els[par].TreeSize > els[biggest].TreeSize {
				biggest = par
			}
		}
		children[biggest] = append(children[biggest], el)
	}

	sizes := make([]int, len(els))
	counted := make([]bool, len(els))
	var tree []int32
	var add func(el int32)
	add = func(el int32) {
		if counted[el] {
			return
		}
		counted[el] = true
		tree = append(tree, el)
		for _, par := range els[el].Parents {
			add(par)
		}
	}
	var visit func(el int32)
	visit = func(el int32) {
		start := len(tree)
		add(el)
		sizes[el] = len(tree)
		for _, child := range children[el] {
			visit(child)
		}

		// Undo
		for _, val := range tree[start:] {
			counted[val] = false
		}
		tree = tree[:start]
	}
	for el := range els {
		if layers[el] <= 0 { // Starters & elements that can't be made
			visit(int32(el))
		}
	}
	return sizes
}
