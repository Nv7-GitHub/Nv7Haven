package base

import (
	"log"
	"sync"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/sevcord/v2"
)

func (b *Base) getMem(c sevcord.Ctx) *types.ServerMem {
	return b.getGuildMem(c.Guild())
}

func (b *Base) getGuildMem(guild string) *types.ServerMem {
	b.lock.RLock()
	v, exists := b.mem[guild]
	b.lock.RUnlock()
	if exists {
		return v
	}

	b.lock.Lock()
	defer b.lock.Unlock()
	v, exists = b.mem[guild]
	if exists { // Made while waiting for lock
		return v
	}
	v = &types.ServerMem{
		CombCache:        make(map[string]types.CombCache),
		CommandStatsTODO: make(map[string]int),
	}

	b.mem[guild] = v
	return v
}

// CreateLock gets the lock for changing the combos & trees of a guild
func (b *Base) CreateLock(guild string) *sync.Mutex {
	return &b.getGuildMem(guild).CreateLock
}

func (b *Base) SaveCombCache(c sevcord.Ctx, comb types.CombCache) {
	mem := b.getMem(c)
	mem.Lock()
	comb.Last = comb.Result
	if comb.Result == -1 {
		comb.Last = mem.CombCache[c.Author().User.ID].Last
	}
	mem.CombCache[c.Author().User.ID] = comb
	mem.Unlock()
}

func (b *Base) GetCombCache(c sevcord.Ctx) (types.CombCache, types.Resp) {
	mem := b.getMem(c)
	mem.RLock()
	v, exists := mem.CombCache[c.Author().User.ID]
	mem.RUnlock()
	if exists {
		return v, types.Ok()
	}
	return types.CombCache{}, types.Fail("You haven't combined anything!")
}

const commandStatUpdateTrigger = 1000

func (b *Base) SaveCommandStats(guild string, mem *types.ServerMem) {
	if mem == nil {
		for gld, mem := range b.mem {
			b.SaveCommandStats(gld, mem)
		}
		return
	}

	todo := mem.CommandStatsTODO

	mem.Lock()
	mem.CommandStatsTODOCnt = 0
	mem.CommandStatsTODO = make(map[string]int)
	mem.Unlock()

	mem.RLock()
	for k, v := range todo {
		if v == 0 {
			continue
		}
		_, err := b.db.Exec("INSERT INTO command_stats (guild, command, count) VALUES ($1, $2, $3) ON CONFLICT (guild, command) DO UPDATE SET count = command_stats.count + $3", guild, k, v)
		if err != nil {
			log.Println("command stats write error", err)
		}
	}
	mem.RUnlock()
}

func (b *Base) IncrementCommandStat(c sevcord.Ctx, name string) {
	// Update command stats TODO
	mem := b.getMem(c)
	mem.Lock()
	mem.CommandStatsTODO[name]++
	mem.CommandStatsTODOCnt++
	mem.Unlock()

	if mem.CommandStatsTODOCnt >= commandStatUpdateTrigger {
		b.SaveCommandStats(c.Guild(), mem)
	}
}
