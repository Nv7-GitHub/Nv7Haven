// Run like "go run . > output.txt"

package main

import (
	"fmt"
	"log"
	"os"
	"reflect"
	"time"

	"github.com/jmoiron/sqlx"
	"github.com/lib/pq"
) // postgres

const (
	dbUser = "postgres"
	dbName = "nv7haven"
	dbPort = "5432"
)

var lastTime = time.Now()

func TimingPrint(message string) {
	fmt.Printf("%s in %v\n", message, time.Since(lastTime))
	lastTime = time.Now()
}

func handle(err error) {
	if err != nil {
		panic(err)
	}
}

func main() {
	fmt.Println("===PATH RECALC===")
	db, err := sqlx.Connect("postgres", "user="+dbUser+" dbname="+dbName+" sslmode=disable port="+dbPort+" host="+os.Getenv("MYSQL_HOST")+" password="+os.Getenv("PASSWORD"))
	if err != nil {
		panic(err)
	}
	TimingPrint("Connected to DB")

	// Get guilds
	var guilds []string
	err = db.Select(&guilds, "SELECT DISTINCT(guild) FROM elements")
	handle(err)
	TimingPrint("Fetched guilds")
	// Create update table
	_, err = db.Exec(`CREATE TABLE elements_update (
		id integer,
		guild text,
		parents integer[],
		treesize integer
 	)`)
	handle(err)

	// Recalc
	for _, guild := range guilds {
		RecalcGuild(guild, db)
	}

	// Update
	_, err = db.Exec(`UPDATE elements SET parents = elements_update.parents, treesize = elements_update.treesize FROM elements_update WHERE elements.id = elements_update.id AND elements.guild = elements_update.guild`)
	handle(err)
	TimingPrint("Updated element")

	// Drop update table
	_, err = db.Exec(`DROP TABLE elements_update`)
	handle(err)
	TimingPrint("Dropped update table")
}

type Combo struct {
	Els    pq.Int32Array `db:"els"`
	Result int32         `db:"result"`
	Done   bool
}

type Element struct {
	Guild    string        `db:"guild"`
	ID       int32         `db:"id"`
	TreeSize int           `db:"treesize"`
	Parents  pq.Int32Array `db:"parents"`
}

func AverageTreeSize(els []Element) {
	var total int
	for _, el := range els {
		total += el.TreeSize
	}
	fmt.Printf("Average tree size: %d\n", total/len(els))
	lastTime = time.Now()
}

// done[id] == run means already counted in this run
func CalcTreeSize(el int32, els []Element, inds []int32, done []int32, run int32) int {
	if done[el] == run {
		return 0
	}
	done[el] = run
	size := 1
	for _, par := range els[inds[el]].Parents {
		size += CalcTreeSize(par, els, inds, done, run)
	}
	return size
}

func RecalcGuild(guild string, db *sqlx.DB) {
	fmt.Printf("===GUILD RECALC: %s===\n", guild)
	done := make(map[int32]struct{})
	for i := int32(1); i <= 4; i++ { // Starters done
		done[i] = struct{}{}
	}

	// Fetch combos
	var combos []Combo
	err := db.Select(&combos, "SELECT els, result FROM combos WHERE guild=$1", guild)
	handle(err)
	TimingPrint("Fetched combos")

	// Fetch elements
	var elements []Element
	err = db.Select(&elements, "SELECT guild, id, treesize, parents FROM elements WHERE guild=$1 ORDER BY id", guild)
	handle(err)
	TimingPrint("Fetched elements")

	// Calc some stats
	AverageTreeSize(elements)

	// Index by ID (IDs can start at 0 or have gaps)
	inds := make([]int32, elements[len(elements)-1].ID+1)
	for i, el := range elements {
		inds[el.ID] = int32(i)
	}
	counted := make([]int32, len(inds))
	run := int32(0)

	// Recalc
	changed := -1
	for changed != 0 {
		changed = 0

		var elemdone []int32
		best := make(map[int32]int) // Smallest tree size in this layer
		// Loop through combos
		for i, comb := range combos {
			// Check if done
			if comb.Done || len(comb.Els) == 0 {
				continue
			}
			_, exists := done[comb.Result]
			if exists {
				combos[i].Done = true
				continue
			}

			// If not done, check if can be done
			valid := true
			for _, elem := range comb.Els {
				_, exists := done[elem] // Check if element has been done, if it hasnt then not ready
				if !exists {
					valid = false
					break
				}
			}
			if !valid {
				continue
			}

			// Check if smallest tree in this layer
			run++
			size := 1
			for _, elem := range comb.Els {
				size += CalcTreeSize(elem, elements, inds, counted, run)
			}
			prev, exists := best[comb.Result]
			if exists && size >= prev {
				continue
			}
			best[comb.Result] = size

			// Update
			elements[inds[comb.Result]].Parents = comb.Els
			elements[inds[comb.Result]].TreeSize = size

			// Add to donelist
			if !exists {
				elemdone = append(elemdone, comb.Result)
			}
		}
		// Update done
		for i := 0; i < len(elemdone); i++ {
			done[elemdone[i]] = struct{}{}
			changed++
		}
	}
	TimingPrint("Recalculated combos")

	// Recalc tree size
	for i, el := range elements {
		_, exists := done[el.ID]
		if exists { // Already calculated
			continue
		}
		run++
		elements[i].TreeSize = CalcTreeSize(el.ID, elements, inds, counted, run)
	}
	TimingPrint("Recalculated tree size")

	// Stats
	AverageTreeSize(elements)

	// Add elements to update table
	BulkInsert(`INSERT INTO elements_update (id, guild, parents, treesize) VALUES (:id, :guild, :parents, :treesize)`, elements, db)
	handle(err)
	TimingPrint("Added elements to update table")
}

// From https://github.com/jmoiron/sqlx/issues/552
func BulkInsert(insertQuery string, myStructs []Element, db *sqlx.DB) {
	tx, err := db.Beginx()
	if err != nil {
		log.Printf("Couldn't begin transaction %+v", err)
		return
	}

	// The number of placeholders allowed in a query is capped at 2^16, therefore,
	// divide 2^16 by the number of fields in the struct, and that is the max
	// number of bulk inserts possible. Use that number to chunk the inserts.
	v := reflect.ValueOf(myStructs[0])
	maxBulkInsert := ((1 << 16) / v.NumField()) - 1

	// send batch requests
	for i := 0; i < len(myStructs); i += maxBulkInsert {
		batch := myStructs[i:Min(i+maxBulkInsert, len(myStructs))]
		_, err := tx.NamedExec(insertQuery, batch)
		if err != nil {
			e := tx.Rollback()
			if e != nil {
				log.Printf("Couldn't rollback %+v", e)
			}
			log.Printf("Couldn't insert batch %+v", err)
			return
		}
	}

	err = tx.Commit()
	if err != nil {
		e := tx.Rollback()
		if e != nil {
			log.Printf("Couldn't rollback %+v", err)
		}
		log.Printf("Couldn't commit %+v", err)
		return
	}
}
func Min(a, b int) int {
	if a <= b {
		return a
	}
	return b
}
