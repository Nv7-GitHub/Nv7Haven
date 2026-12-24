/-
Proofs for eod/base/tree.go. Check with `lean Tree.lean` (Lean 4, no Mathlib).

S = starters, C = combos (empty combos are ignored, so C never has them)
p = elements.parents, L = layer of each element
-/
namespace Tree

variable {α : Type}

structure Combo (α : Type) where
  els : List α
  res : α

/-- `D S C n e`: `e` can be made from the starters in at most `n` layers -/
inductive D (S : α → Prop) (C : Combo α → Prop) : Nat → α → Prop
  | start {n e} : S e → D S C n e
  | step {n e} (c : Combo α) : C c → c.res = e → (∀ x ∈ c.els, D S C n x) → D S C (n+1) e

def Der (S : α → Prop) (C : Combo α → Prop) (e : α) : Prop := ∃ n, D S C n e

/-- `n` is the lowest number of layers `e` can be made in -/
def Layer (S : α → Prop) (C : Combo α → Prop) (e : α) (n : Nat) : Prop :=
  D S C n e ∧ ∀ m, D S C m e → n ≤ m

/-- `y` is in the tree of `e` -/
inductive Reach (p : α → List α) : α → α → Prop
  | refl {e} : Reach p e e
  | step {e x y} : x ∈ p e → Reach p x y → Reach p e y

/-- The invariant -/
structure Valid (S : α → Prop) (C : Combo α → Prop) (p : α → List α) (L : α → Nat) : Prop where
  layer : ∀ e, Der S C e → Layer S C e (L e)
  start : ∀ e, S e → p e = []
  combo : ∀ e, Der S C e → ¬ S e → C ⟨p e, e⟩ ∧ ∀ x ∈ p e, Der S C x ∧ L x < L e

variable {S : α → Prop} {C C' : Combo α → Prop} {p p' : α → List α} {L L' : α → Nat}

/-! ## Basics -/

theorem D.mono {n m e} (h : D S C n e) (hm : n ≤ m) : D S C m e := by
  induction h generalizing m with
  | start hs => exact .start hs
  | step c hc hr _ ih =>
    cases m with
    | zero => omega
    | succ m => exact .step c hc hr fun x hx => ih x hx (by omega)

theorem D.sub {n e} (hC : ∀ c, C c → C' c) (h : D S C n e) : D S C' n e := by
  induction h with
  | start hs => exact .start hs
  | step c hc hr _ ih => exact .step c (hC c hc) hr ih

theorem least {P : Nat → Prop} : ∀ n, P n → ∃ m, P m ∧ ∀ k, P k → m ≤ k := by
  intro n
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro h
    by_cases hk : ∃ k, k < n ∧ P k
    · obtain ⟨k, hlt, hP⟩ := hk
      exact ih k hlt hP
    · exact ⟨n, h, fun k hP => Nat.le_of_not_lt fun hlt => hk ⟨k, hlt, hP⟩⟩

theorem exists_layer {e} (h : Der S C e) : ∃ n, Layer S C e n := by
  obtain ⟨n, hn⟩ := h
  exact least n hn

/-- Ingredients that can all be made can be made within one common bound -/
theorem common_bound : ∀ l : List α, (∀ x ∈ l, Der S C x) → ∃ n, ∀ x ∈ l, D S C n x := by
  intro l
  induction l with
  | nil => exact fun _ => ⟨0, fun x hx => by cases hx⟩
  | cons a l ih =>
    intro h
    obtain ⟨n, hn⟩ := ih fun x hx => h x (List.mem_cons_of_mem _ hx)
    obtain ⟨m, hm⟩ := h a List.mem_cons_self
    refine ⟨max n m, fun x hx => ?_⟩
    cases hx with
    | head => exact hm.mono (Nat.le_max_right ..)
    | tail _ hx => exact (hn x hx).mono (Nat.le_max_left ..)

/-! ## The invariant gives the properties we want -/

/-- Property 1a: the stored tree itself (only using combos picked in `parents`) has `L e` layers -/
theorem stored_tree_layers (v : Valid S C p L) :
    ∀ n e, L e ≤ n → Der S C e → D S (fun c => C c ∧ c.els = p c.res) (L e) e := by
  intro n
  induction n with
  | zero =>
    intro e hn he
    by_cases hs : S e
    · exact .start hs
    · have hD := (v.layer e he).1
      rw [Nat.le_zero.mp hn] at hD
      cases hD with
      | start h => exact absurd h hs
  | succ n ih =>
    intro e hn he
    by_cases hs : S e
    · exact .start hs
    · obtain ⟨hc, hx⟩ := v.combo e he hs
      cases hL : L e with
      | zero =>
        have hD := (v.layer e he).1
        rw [hL] at hD
        cases hD with
        | start h => exact absurd h hs
      | succ k =>
        refine .step ⟨p e, e⟩ ⟨hc, rfl⟩ rfl fun x hxp => ?_
        have ⟨hd, hlt⟩ := hx x hxp
        exact (ih x (by omega) hd).mono (by omega)

/-- Property 1b: no other choice of parents has fewer layers -/
theorem no_shallower_tree (v : Valid S C p L) (q : α → List α) {m e}
    (h : D S (fun c => C c ∧ c.els = q c.res) m e) : L e ≤ m :=
  have h' := h.sub fun _ hc => hc.1
  (v.layer e ⟨m, h'⟩).2 m h'

theorem reach_layer (v : Valid S C p L) {x y} (h : Reach p x y) :
    Der S C x → Der S C y ∧ L y ≤ L x := by
  induction h with
  | refl => exact fun hx => ⟨hx, Nat.le_refl _⟩
  | @step e x y hx _ ih =>
    intro he
    by_cases hs : S e
    · rw [v.start e hs] at hx; cases hx
    · have ⟨hd, hlt⟩ := (v.combo e he hs).2 x hx
      have ⟨hy, hle⟩ := ih hd
      exact ⟨hy, by omega⟩

/-- Property 3: no element is below itself in its tree -/
theorem no_loops (v : Valid S C p L) {e x} (he : Der S C e) (hx : x ∈ p e) : ¬ Reach p x e := by
  intro hr
  by_cases hs : S e
  · rw [v.start e hs] at hx; cases hx
  · have ⟨hd, hlt⟩ := (v.combo e he hs).2 x hx
    have ⟨_, hle⟩ := reach_layer v hr hd
    omega

/-- Property 2: the tree is the element + the *union* of its parents' trees -/
theorem tree_union {e y} : Reach p e y ↔ y = e ∨ ∃ x ∈ p e, Reach p x y := by
  constructor
  · intro h
    cases h with
    | refl => exact .inl rfl
    | step hx hr => exact .inr ⟨_, hx, hr⟩
  · rintro (rfl | ⟨x, hx, hr⟩)
    · exact .refl
    · exact .step hx hr

/-- `n` distinct elements satisfy `P` -/
def Count (P : α → Prop) (n : Nat) : Prop :=
  ∃ l : List α, l.Nodup ∧ (∀ x, x ∈ l ↔ P x) ∧ l.length = n

/-- A new tree size is 1 + the distinct elements in the ingredients' trees (`e` isn't one of them) -/
theorem treesize_step (v : Valid S C p L) {e n} (he : Der S C e)
    (h : Count (fun y => ∃ x ∈ p e, Reach p x y) n) : Count (Reach p e) (n+1) := by
  obtain ⟨l, hnd, hmem, hlen⟩ := h
  refine ⟨e :: l, List.nodup_cons.mpr ⟨fun hin => ?_, hnd⟩, fun x => ?_, by simp [hlen]⟩
  · obtain ⟨x, hx, hr⟩ := (hmem e).mp hin
    exact no_loops v he hx hr
  · rw [List.mem_cons, hmem, tree_union]

/-- Adding up the parents' sizes is not the tree size: made from itself + itself `n` times,
the sum is 2^(n+1)-1 but there are only n+1 elements -/
def addedUp : Nat → Nat
  | 0 => 1
  | n+1 => addedUp n + addedUp n + 1

theorem addedUp_exponential (n : Nat) : addedUp n + 1 = 2 ^ (n+1) := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [addedUp]; rw [Nat.pow_succ]; omega

/-! ## Finding layers (treeLayers)

`done` = elements already gone through, `q` = rest of `order`, both with layers.
`missing[comb] == 0` in Go is "every ingredient has been gone through". -/

inductive Queue (S : α → Prop) (C : Combo α → Prop) : List (α × Nat) → List (α × Nat) → Prop
  | init {q} : (∀ e n, (e, n) ∈ q ↔ S e ∧ n = 0) → (q.map Prod.fst).Nodup → Queue S C [] q
  | pop {done x n q} (new : List α) : Queue S C done ((x, n) :: q) → new.Nodup →
      (∀ r, r ∈ new ↔ (∃ c, C c ∧ c.res = r ∧ x ∈ c.els ∧
          ∀ y ∈ c.els, y ∈ (done ++ [(x, n)]).map Prod.fst) ∧
        r ∉ (done ++ (x, n) :: q).map Prod.fst) →
      Queue S C (done ++ [(x, n)]) (q ++ new.map fun r => (r, n+1))

structure QueueInv (S : α → Prop) (C : Combo α → Prop) (done q : List (α × Nat)) : Prop where
  sound : ∀ x n, (x, n) ∈ done ++ q → D S C n x
  low : ∀ x n, (x, n) ∈ done ++ q → ∀ m, D S C m x → n ≤ m
  sorted : (done ++ q).Pairwise fun a b => a.2 ≤ b.2
  near : ∀ a ∈ q, ∀ b ∈ q, b.2 ≤ a.2 + 1
  nodup : ((done ++ q).map Prod.fst).Nodup
  starters : ∀ x, S x → x ∈ (done ++ q).map Prod.fst
  closed : ∀ c, C c → (∀ y ∈ c.els, y ∈ done.map Prod.fst) → c.res ∈ (done ++ q).map Prod.fst

/-- Everything up to the layer being gone through has been found -/
theorem QueueInv.found {done q x n} (h : QueueInv S C done ((x, n) :: q)) {m y}
    (hy : D S C m y) : m ≤ n → y ∈ (done ++ (x, n) :: q).map Prod.fst := by
  induction hy with
  | start hs => exact fun _ => h.starters _ hs
  | @step m y c hc hr hx ih =>
    intro hm
    subst hr
    refine h.closed c hc fun z hz => ?_
    have hz' := ih z hz (by omega)
    rw [List.map_append, List.mem_append] at hz'
    rcases hz' with hz' | hz'
    · exact hz'
    · obtain ⟨⟨z', k⟩, hk, rfl⟩ := List.mem_map.mp hz'
      have h1 := h.low z' k (List.mem_append_right _ hk) m (hx _ hz)
      have h2 : n ≤ k := by
        have hs := (List.pairwise_append.mp h.sorted).2.1
        rcases List.mem_cons.mp hk with he | he
        · cases he; exact Nat.le_refl _
        · exact (List.pairwise_cons.mp hs).1 _ he
      omega

theorem queue_inv (hne : ∀ c, C c → c.els ≠ []) {done q} (h : Queue S C done q) :
    QueueInv S C done q := by
  induction h with
  | @init q hq hnd =>
    refine ⟨fun x n h => ?_, fun x n h m _ => ?_, ?_, fun a ha b hb => ?_, by simpa using hnd,
      fun x hs => ?_, fun c hc hall => ?_⟩
    · exact .start ((hq x n).mp (by simpa using h)).1
    · have := ((hq x n).mp (by simpa using h)).2; omega
    · refine List.Pairwise.imp_of_mem (R := fun _ _ => True) ?_ (List.pairwise_of_forall (by simp))
      intro a b ha _ _
      have := ((hq a.1 a.2).mp (by simpa using ha)).2
      omega
    · have := ((hq b.1 b.2).mp hb).2; omega
    · exact List.mem_map.mpr ⟨(x, 0), by simpa using (hq x 0).mpr ⟨hs, rfl⟩, rfl⟩
    · obtain ⟨y, hy⟩ := List.exists_mem_of_ne_nil _ (hne c hc)
      have := hall y hy
      simp at this
  | @pop done x n q new _ hnd hnew ih =>
    have hassoc : done ++ [(x, n)] ++ (q ++ new.map fun r => (r, n+1)) =
        (done ++ (x, n) :: q) ++ new.map fun r => (r, n+1) := by simp
    have hsorted := List.pairwise_append.mp ih.sorted
    have hhead := List.pairwise_cons.mp hsorted.2.1
    have hmemnew : ∀ y k, (y, k) ∈ (new.map fun r => (r, n+1)) → y ∈ new ∧ k = n+1 := by
      intro y k h
      obtain ⟨r, hr, he⟩ := List.mem_map.mp h
      cases he; exact ⟨hr, rfl⟩
    have hle : ∀ a ∈ done ++ (x, n) :: q, a.2 ≤ n + 1 := by
      intro a ha
      rcases List.mem_append.mp ha with ha | ha
      · have := hsorted.2.2 a ha (x, n) List.mem_cons_self; simp at this; omega
      · exact ih.near (x, n) List.mem_cons_self a ha
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
    · intro y k hy
      rw [hassoc] at hy
      rcases List.mem_append.mp hy with hy | hy
      · exact ih.sound y k hy
      · obtain ⟨hr, rfl⟩ := hmemnew y k hy
        obtain ⟨⟨c, hc, hcr, _, hall⟩, _⟩ := (hnew y).mp hr
        refine .step c hc hcr fun z hz => ?_
        obtain ⟨⟨z', j⟩, hj, rfl⟩ := List.mem_map.mp (hall z hz)
        have hj' : (z', j) ∈ done ++ (x, n) :: q := by
          rcases List.mem_append.mp hj with hj | hj
          · exact List.mem_append_left _ hj
          · rw [List.mem_singleton] at hj; rw [hj]; simp
        refine (ih.sound z' j hj').mono ?_
        rcases List.mem_append.mp hj with hj | hj
        · exact hsorted.2.2 _ hj (x, n) List.mem_cons_self
        · rw [List.mem_singleton] at hj; cases hj; exact Nat.le_refl _
    · intro y k hy m hm
      rw [hassoc] at hy
      rcases List.mem_append.mp hy with hy | hy
      · exact ih.low y k hy m hm
      · obtain ⟨hr, rfl⟩ := hmemnew y k hy
        have hnot := ((hnew y).mp hr).2
        exact Nat.lt_of_not_le fun hle => hnot (ih.found hm hle)
    · rw [hassoc]
      refine List.pairwise_append.mpr ⟨ih.sorted, ?_, fun a ha b hb => ?_⟩
      · refine List.Pairwise.imp_of_mem (R := fun _ _ => True) ?_ (List.pairwise_of_forall (by simp))
        intro a b ha hb _
        have := (hmemnew a.1 a.2 ha).2
        have := (hmemnew b.1 b.2 hb).2
        omega
      · have := (hmemnew b.1 b.2 hb).2
        have := hle a ha
        omega
    · intro a ha b hb
      have h1 : n ≤ a.2 := by
        rcases List.mem_append.mp ha with ha | ha
        · exact hhead.1 a ha
        · have := (hmemnew a.1 a.2 ha).2; omega
      have h2 : b.2 ≤ n + 1 := by
        rcases List.mem_append.mp hb with hb | hb
        · exact hle b (List.mem_append_right _ (List.mem_cons_of_mem _ hb))
        · have := (hmemnew b.1 b.2 hb).2; omega
      omega
    · rw [hassoc, List.map_append]
      have hmap : (new.map fun r => (r, n+1)).map Prod.fst = new := by simp [Function.comp_def]
      rw [hmap]
      refine List.nodup_append.mpr ⟨ih.nodup, hnd, fun a ha b hb hab => ?_⟩
      exact ((hnew b).mp hb).2 (hab ▸ ha)
    · intro y hs
      rw [hassoc, List.map_append]
      exact List.mem_append_left _ (ih.starters y hs)
    · intro c hc hall
      rw [hassoc, List.map_append]
      by_cases hin : c.res ∈ (done ++ (x, n) :: q).map Prod.fst
      · exact List.mem_append_left _ hin
      · refine List.mem_append_right _ (List.mem_map.mpr ⟨(c.res, n+1), List.mem_map.mpr ⟨c.res, ?_, rfl⟩, rfl⟩)
        refine (hnew c.res).mpr ⟨⟨c, hc, rfl, ?_, hall⟩, hin⟩
        apply Classical.byContradiction
        intro hx
        refine hin (ih.closed c hc fun y hy => ?_)
        have := hall y hy
        rw [List.map_append, List.mem_append] at this
        rcases this with h | h
        · exact h
        · simp at h; exact absurd (h ▸ hy) hx

/-- When the queue is empty, `order` has exactly the elements that can be made, with their layers -/
theorem queue_correct (hne : ∀ c, C c → c.els ≠ []) {order} (h : Queue S C order []) :
    (∀ e n, (e, n) ∈ order ↔ Layer S C e n) ∧ (∀ e, e ∈ order.map Prod.fst ↔ Der S C e) := by
  have hi := queue_inv hne h
  have hall : ∀ {n e}, D S C n e → e ∈ order.map Prod.fst := by
    intro n e hd
    induction hd with
    | start hs => simpa using hi.starters _ hs
    | step c hc hr _ ih => subst hr; simpa using hi.closed c hc ih
  have hlay : ∀ e n, (e, n) ∈ order → Layer S C e n := fun e n h =>
    ⟨hi.sound e n (by simpa using h), hi.low e n (by simpa using h)⟩
  refine ⟨fun e n => ⟨hlay e n, fun hl => ?_⟩, fun e => ⟨fun h => ?_, fun ⟨n, hn⟩ => hall hn⟩⟩
  · obtain ⟨⟨e', k⟩, hk, rfl⟩ := List.mem_map.mp (hall hl.1)
    have h1 := hlay e' k hk
    have : k = n := Nat.le_antisymm (h1.2 n hl.1) (hl.2 k h1.1)
    exact this ▸ hk
  · obtain ⟨⟨e', k⟩, hk, rfl⟩ := List.mem_map.mp h
    exact ⟨k, (hlay e' k hk).1⟩

/-- Any choice of combos from lower layers restores the invariant (RecalcTree) -/
theorem rebuild (hL : ∀ e, Der S C e → Layer S C e (L e)) (hs : ∀ e, S e → p e = [])
    (hp : ∀ e, Der S C e → ¬ S e → C ⟨p e, e⟩ ∧ ∀ x ∈ p e, Der S C x ∧ L x < L e) :
    Valid S C p L := ⟨hL, hs, hp⟩

/-- ...and there always is one to choose -/
theorem rebuild_exists (hL : ∀ e, Der S C e → Layer S C e (L e)) {e} (he : Der S C e) (hs : ¬ S e) :
    ∃ q, C ⟨q, e⟩ ∧ ∀ x ∈ q, Der S C x ∧ L x < L e := by
  have hD := (hL e he).1
  generalize hn : L e = n at hD
  cases hD with
  | start h => exact absurd h hs
  | step c hc hr hx =>
    subst hr
    refine ⟨c.els, hc, fun x h => ⟨⟨_, hx x h⟩, ?_⟩⟩
    have := (hL x ⟨_, hx x h⟩).2 _ (hx x h)
    omega

/-! ## Creating combos -/

/-- A combo that doesn't make its result in fewer layers changes no layer of any element -/
theorem insert_layers (c : Combo α) (h : ∀ n, (∀ x ∈ c.els, D S C n x) → D S C (n+1) c.res) {n e} :
    D S (fun k => C k ∨ k = c) n e ↔ D S C n e := by
  constructor
  · intro hd
    induction hd with
    | start hs => exact .start hs
    | step k hk hr _ ih =>
      rcases hk with hk | rfl
      · exact .step k hk hr ih
      · subst hr; exact h _ ih
  · exact fun hd => hd.sub fun _ => .inl

/-- ...so only the combo has to be inserted -/
theorem insert_valid (c : Combo α) (v : Valid S C p L)
    (h : ∀ n, (∀ x ∈ c.els, D S C n x) → D S C (n+1) c.res) :
    Valid S (fun k => C k ∨ k = c) p L := by
  have hd : ∀ e, Der S (fun k => C k ∨ k = c) e ↔ Der S C e := fun e =>
    ⟨fun ⟨n, hn⟩ => ⟨n, (insert_layers c h).mp hn⟩, fun ⟨n, hn⟩ => ⟨n, (insert_layers c h).mpr hn⟩⟩
  refine ⟨fun e he => ?_, v.start, fun e he hs => ?_⟩
  · have hl := v.layer e ((hd e).mp he)
    exact ⟨(insert_layers c h).mpr hl.1, fun m hm => hl.2 m ((insert_layers c h).mp hm)⟩
  · have ⟨hc, hx⟩ := v.combo e ((hd e).mp he) hs
    exact ⟨.inl hc, fun x h => ⟨(hd x).mpr (hx x h).1, (hx x h).2⟩⟩

/-- The check done in Go: `M` = highest ingredient layer, needs `L res ≤ M+1` -/
theorem insert_check (c : Combo α) (v : Valid S C p L) (hr : Der S C c.res) {y} (hy : y ∈ c.els)
    (h : L c.res ≤ L y + 1) : ∀ n, (∀ x ∈ c.els, D S C n x) → D S C (n+1) c.res := by
  intro n hx
  have := (v.layer y ⟨n, hx y hy⟩).2 n (hx y hy)
  exact (v.layer _ hr).1.mono (by omega)

/-- A new element can't change any other element -/
theorem new_element [DecidableEq α] (c : Combo α) (v : Valid S C p L) {y}
    (hS : ¬ S c.res) (hnew : ∀ k, C k → k.res ≠ c.res ∧ c.res ∉ k.els)
    (hels : ∀ x ∈ c.els, Der S C x) (hy : y ∈ c.els) (hmax : ∀ x ∈ c.els, L x ≤ L y) :
    Valid S (fun k => C k ∨ k = c)
      (fun e => if e = c.res then c.els else p e) (fun e => if e = c.res then L y + 1 else L e) := by
  have hnd : ¬ Der S C c.res := by
    rintro ⟨n, hn⟩
    cases hn with
    | start h => exact hS h
    | step k hk hr _ => exact (hnew k hk).1 hr
  have hne : ∀ {x}, Der S C x → x ≠ c.res := fun hx he => hnd (he ▸ hx)
  have hback : ∀ {n e}, D S (fun k => C k ∨ k = c) n e → e ≠ c.res → D S C n e := by
    intro n e hd
    induction hd with
    | start hs => exact fun _ => .start hs
    | step k hk hr _ ih =>
      intro he
      rcases hk with hk | rfl
      · exact .step k hk hr fun x hx => ih x hx fun h => (hnew k hk).2 (h ▸ hx)
      · exact absurd hr.symm he
  have hfwd : ∀ {n e}, D S C n e → D S (fun k => C k ∨ k = c) n e := fun h => h.sub fun _ => .inl
  refine ⟨fun e he => ?_, fun e hs => ?_, fun e he hs => ?_⟩
  · by_cases h : e = c.res
    · subst h
      simp only [ite_true]
      refine ⟨.step c (.inr rfl) rfl fun x hx => hfwd ((v.layer x (hels x hx)).1.mono (hmax x hx)), ?_⟩
      intro m hm
      cases hm with
      | start h => exact absurd h hS
      | step k hk hr hx =>
        rcases hk with hk | rfl
        · exact absurd hr (hnew k hk).1
        · have := (v.layer y (hels y hy)).2 _ (hback (hx y hy) (hne (hels y hy)))
          omega
    · simp only [h, ite_false]
      obtain ⟨n, hn⟩ := he
      have hl := v.layer e ⟨n, hback hn h⟩
      exact ⟨hfwd hl.1, fun m hm => hl.2 m (hback hm h)⟩
  · have h : e ≠ c.res := fun h => hS (h ▸ hs)
    simp only [h, ite_false]; exact v.start e hs
  · by_cases h : e = c.res
    · subst h
      simp only [ite_true]
      refine ⟨.inr trivial, fun x hx => ?_⟩
      have hd := hels x hx
      simp only [hne hd, ite_false]
      exact ⟨hd.elim fun n hn => ⟨n, hfwd hn⟩, Nat.lt_succ_of_le (hmax x hx)⟩
    · simp only [h, ite_false]
      obtain ⟨n, hn⟩ := he
      have ⟨hc, hx⟩ := v.combo e ⟨n, hback hn h⟩ hs
      refine ⟨.inl hc, fun x hxp => ?_⟩
      have ⟨hd, hlt⟩ := hx x hxp
      simp only [hne hd, ite_false]
      exact ⟨hd.elim fun n hn => ⟨n, hfwd hn⟩, hlt⟩

/-! ## Deleting combos -/

/-- Anything made in fewer layers than `e` is made without `e` -/
theorem avoid {e n x} (hx : D S C n x) (hn : ∀ m, D S C m e → n < m) :
    D S (fun k => C k ∧ k.res ≠ e) n x := by
  induction hx with
  | start hs => exact .start hs
  | step c hc hr hx ih =>
    refine .step c ⟨hc, fun he => ?_⟩ hr fun y hy => ih y hy fun m hm => ?_
    · exact absurd (hn _ (.step c hc he hx)) (Nat.lt_irrefl _)
    · have := hn m hm; omega

/-- If the result can still be made, so can everything else -/
theorem delete_keeps (c : Combo α) (h : Der S (fun k => C k ∧ k ≠ c) c.res) {e}
    (he : Der S C e) : Der S (fun k => C k ∧ k ≠ c) e := by
  obtain ⟨n, hn⟩ := he
  induction hn with
  | start hs => exact ⟨0, .start hs⟩
  | step k hk hr _ ih =>
    by_cases hkc : k = c
    · subst hkc; exact hr ▸ h
    · obtain ⟨m, hm⟩ := common_bound k.els ih
      exact ⟨m+1, .step k ⟨hk, hkc⟩ hr hm⟩

/-- A combo can be deleted iff another combo of the same element can be made without that element.
One search that ignores the element's combos answers this for all of its combos at once. -/
theorem deletable_iff (c : Combo α) :
    Der S (fun k => C k ∧ k ≠ c) c.res ↔
      S c.res ∨ ∃ k, C k ∧ k ≠ c ∧ k.res = c.res ∧
        ∀ x ∈ k.els, Der S (fun j => C j ∧ j.res ≠ c.res) x := by
  constructor
  · intro h
    obtain ⟨n, hn, hmin⟩ := exists_layer h
    cases hn with
    | start hs => exact .inl hs
    | step k hk hr hx =>
      refine .inr ⟨k, hk.1, hk.2, hr, fun x hxk => ?_⟩
      have h := avoid (hx x hxk) fun m hm => hmin m hm
      exact ⟨_, h.sub fun j hj => ⟨hj.1.1, hj.2⟩⟩
  · rintro (hs | ⟨k, hk, hne, hr, hx⟩)
    · exact ⟨0, .start hs⟩
    · obtain ⟨m, hm⟩ := common_bound k.els hx
      exact ⟨m+1, .step k ⟨hk, hne⟩ hr fun x hxk =>
        (hm x hxk).sub fun j hj => ⟨hj.1, fun hjc => hj.2 (hjc ▸ rfl)⟩⟩

/-! ## Unchanged trees -/

/-- If nothing in a tree got new parents, the tree (& its size) is the same -/
theorem same_tree {e} (h : ∀ x, Reach p e x → p' x = p x) {y} : Reach p' e y ↔ Reach p e y := by
  constructor
  · intro hr
    induction hr with
    | refl => exact .refl
    | @step e x y hx _ ih =>
      have hx' : x ∈ p e := h e .refl ▸ hx
      exact .step hx' (ih fun z hz => h z (.step hx' hz))
  · intro hr
    induction hr with
    | refl => exact .refl
    | @step e x y hx _ ih =>
      exact .step (h e .refl ▸ hx) (ih fun z hz => h z (.step hx hz))

theorem Count.congr {P Q : α → Prop} {n} (h : ∀ x, P x ↔ Q x) (hp : Count P n) : Count Q n := by
  obtain ⟨l, hnd, hm, hl⟩ := hp
  exact ⟨l, hnd, fun x => (hm x).trans (h x), hl⟩

/-! ## Counting tree sizes (treeSizes) -/

theorem closed_reach {pre : List α} (h : ∀ x ∈ pre, ∀ y ∈ p x, y ∈ pre) {x y} (hr : Reach p x y) :
    x ∈ pre → y ∈ pre := by
  induction hr with
  | refl => exact id
  | step hx _ ih => exact fun he => ih (h _ he _ hx)

/-- `add` in treeSizes, `count` in RecalcTree & CalcTreeSize in the recalc tool, for each of a list of elements:
elements, counted before, counted after, how many were added -/
inductive Calc (p : α → List α) : List α → List α → List α → Nat → Prop
  | nil {c} : Calc p [] c c 0
  | seen {x xs c c' n} : x ∈ c → Calc p xs c c' n → Calc p (x :: xs) c c' n
  | new {x xs c c1 c2 a b} : x ∉ c → Calc p (p x) (x :: c) c1 a → Calc p xs c1 c2 b →
      Calc p (x :: xs) c c2 (1 + a + b)

structure CalcInv (p : α → List α) (xs c c' : List α) (n : Nat) : Prop where
  nodup : c'.Nodup
  keep : ∀ y ∈ c, y ∈ c'
  all : ∀ y ∈ xs, y ∈ c'
  reach : ∀ y ∈ c', y ∈ c ∨ ∃ x ∈ xs, Reach p x y
  closed : ∀ y ∈ c', y ∈ c ∨ ∀ x ∈ p y, x ∈ c'
  len : c'.length = c.length + n

theorem calc_inv {xs c c' : List α} {n} (h : Calc p xs c c' n) : c.Nodup → CalcInv p xs c c' n := by
  induction h with
  | nil => exact fun hnd => ⟨hnd, fun _ h => h, fun _ h => (by cases h), fun _ h => .inl h, fun _ h => .inl h, rfl⟩
  | @seen x xs c c' n hx _ ih =>
    intro hnd
    have h := ih hnd
    refine ⟨h.nodup, h.keep, fun y hy => ?_, fun y hy => ?_, h.closed, h.len⟩
    · rcases List.mem_cons.mp hy with rfl | hy
      · exact h.keep _ hx
      · exact h.all y hy
    · exact (h.reach y hy).imp id fun ⟨z, hz, hr⟩ => ⟨z, List.mem_cons_of_mem _ hz, hr⟩
  | @new x xs c c1 c2 a b hx _ _ ih1 ih2 =>
    intro hnd
    have h1 := ih1 (List.nodup_cons.mpr ⟨hx, hnd⟩)
    have h2 := ih2 h1.nodup
    refine ⟨h2.nodup, fun y hy => h2.keep y (h1.keep y (List.mem_cons_of_mem _ hy)), fun y hy => ?_,
      fun y hy => ?_, fun y hy => ?_, ?_⟩
    · rcases List.mem_cons.mp hy with rfl | hy
      · exact h2.keep _ (h1.keep _ List.mem_cons_self)
      · exact h2.all y hy
    · rcases h2.reach y hy with h | ⟨z, hz, hr⟩
      · rcases h1.reach y h with h | ⟨z, hz, hr⟩
        · rcases List.mem_cons.mp h with rfl | h
          · exact .inr ⟨_, List.mem_cons_self, .refl⟩
          · exact .inl h
        · exact .inr ⟨x, List.mem_cons_self, .step hz hr⟩
      · exact .inr ⟨z, List.mem_cons_of_mem _ hz, hr⟩
    · rcases h2.closed y hy with h | h
      · rcases h1.closed y h with h | h
        · rcases List.mem_cons.mp h with rfl | h
          · exact .inr fun z hz => h2.keep z (h1.all z hz)
          · exact .inl h
        · exact .inr fun z hz => h2.keep z (h z hz)
      · exact .inr h
    · have l1 := h1.len
      have l2 := h2.len
      simp only [List.length_cons] at l1
      omega

theorem calc_correct {xs c' : List α} {n} (h : Calc p xs [] c' n) :
    Count (fun y => ∃ x ∈ xs, Reach p x y) n := by
  have hi := calc_inv h List.nodup_nil
  refine ⟨c', hi.nodup, fun y => ⟨fun hy => (hi.reach y hy).resolve_left (by simp), ?_⟩, by simpa using hi.len⟩
  rintro ⟨x, hx, hr⟩
  exact closed_reach (fun x hx => (hi.closed x hx).resolve_left (by simp)) hr (hi.all x hx)

theorem reach_snoc {e x y} (h : Reach p e x) (hy : y ∈ p x) : Reach p e y := by
  induction h with
  | refl => exact .step hy .refl
  | step hx _ ih => exact .step hx (ih hy)

/-- `visit` in treeSizes: element & `tree` after adding it. Starts with nothing, or with the tree of the
parent it was visited from (`tree` is put back after every child) -/
inductive Visit (p : α → List α) : α → List α → Prop
  | root {e tree n} : Calc p [e] [] tree n → Visit p e tree
  | child {a e before tree n} : Visit p a before → a ∈ p e → Calc p [e] before tree n → Visit p e tree

theorem visit_tree {e : α} {tree : List α} (h : Visit p e tree) :
    tree.Nodup ∧ ∀ y, y ∈ tree ↔ Reach p e y := by
  induction h with
  | @root e tree n hc =>
    have hi := calc_inv hc List.nodup_nil
    refine ⟨hi.nodup, fun y => ⟨fun hy => ?_, fun hr => ?_⟩⟩
    · obtain ⟨x, hx, hr⟩ := (hi.reach y hy).resolve_left (by simp)
      exact List.mem_singleton.mp hx ▸ hr
    · exact closed_reach (fun x hx => (hi.closed x hx).resolve_left (by simp)) hr (hi.all e (by simp))
  | @child a e before tree n _ ha hc ih =>
    obtain ⟨hnd, hm⟩ := ih
    have hi := calc_inv hc hnd
    refine ⟨hi.nodup, fun y => ⟨fun hy => ?_, fun hr => ?_⟩⟩
    · rcases hi.reach y hy with h | ⟨x, hx, hr⟩
      · exact .step ha ((hm y).mp h)
      · exact List.mem_singleton.mp hx ▸ hr
    · refine closed_reach (fun x hx y hy => ?_) hr (hi.all e (by simp))
      rcases hi.closed x hx with h | h
      · exact hi.keep y ((hm y).mpr (reach_snoc ((hm x).mp h) hy))
      · exact h y hy

/-- The size is the number of distinct elements in the tree, whichever parent it was visited from -/
theorem visit_correct {e : α} {tree : List α} (h : Visit p e tree) : Count (Reach p e) tree.length :=
  ⟨tree, (visit_tree h).1, (visit_tree h).2, rfl⟩

/-! ## The whole system -/

variable {E : α → Prop} {ts ts' : α → Nat}

/-- The new parents give the lowest layers & no loops, no matter what the old parents were -/
theorem recalc_valid (hne : ∀ c, C c → c.els ≠ []) {order : List (α × Nat)}
    (hq : Queue S C order [])
    (hstart : ∀ e, S e → p' e = [])
    (hpick : ∀ e n, (e, n) ∈ order → ¬ S e →
      C ⟨p' e, e⟩ ∧ ∀ x ∈ p' e, ∃ m, (x, m) ∈ order ∧ m < n) :
    ∃ L, Valid S C p' L := by
  obtain ⟨hlay, _⟩ := queue_correct hne hq
  have hL : ∃ L : α → Nat, ∀ e, Der S C e → Layer S C e (L e) := by
    have h : ∀ e, ∃ n, Der S C e → Layer S C e n := fun e =>
      (Classical.em (Der S C e)).elim (fun h => (exists_layer h).imp fun _ hn _ => hn)
        fun h => ⟨0, fun he => absurd he h⟩
    exact ⟨fun e => Classical.choose (h e), fun e => Classical.choose_spec (h e)⟩
  obtain ⟨L, hL⟩ := hL
  have huniq : ∀ {e n}, (e, n) ∈ order → L e = n := fun {e n} h => by
    have h1 := (hlay e n).mp h
    have h2 := hL e ⟨n, h1.1⟩
    exact Nat.le_antisymm (h2.2 n h1.1) (h1.2 _ h2.1)
  have v : Valid S C p' L := by
    refine rebuild hL hstart fun e he hs => ?_
    obtain ⟨hc, hx⟩ := hpick e (L e) ((hlay e _).mpr (hL e he)) hs
    refine ⟨hc, fun x h => ?_⟩
    obtain ⟨m, hm, hlt⟩ := hx x h
    exact ⟨⟨m, ((hlay x m).mp hm).1⟩, by rw [huniq hm]; exact hlt⟩
  exact ⟨L, v⟩

/-- The new parents RecalcTree needs always exist -/
theorem recalc_pick (hne : ∀ c, C c → c.els ≠ []) {order : List (α × Nat)}
    (hq : Queue S C order []) {e n} (he : (e, n) ∈ order) (hs : ¬ S e) :
    ∃ q, C ⟨q, e⟩ ∧ ∀ x ∈ q, ∃ m, (x, m) ∈ order ∧ m < n := by
  obtain ⟨hlay, _⟩ := queue_correct hne hq
  have hl := (hlay e n).mp he
  have hD := hl.1
  cases hD with
  | start h => exact absurd h hs
  | step c hc hr hx =>
    subst hr
    refine ⟨c.els, hc, fun x h => ?_⟩
    obtain ⟨m, hm⟩ := exists_layer ⟨_, hx x h⟩
    exact ⟨m, (hlay x m).mpr hm, Nat.lt_succ_of_le (hm.2 _ (hx x h))⟩

/-- CheckCombo gets the right layers from only `parents`: 1 + the highest of the parents -/
theorem check_layer (v : Valid S C p L) {e} (he : Der S C e) (hs : ¬ S e) (hne : p e ≠ []) :
    ∃ y ∈ p e, (∀ x ∈ p e, L x ≤ L y) ∧ L e = L y + 1 := by
  obtain ⟨hc, hx⟩ := v.combo e he hs
  have hmax : ∀ l : List α, l ≠ [] → ∃ y ∈ l, ∀ x ∈ l, L x ≤ L y := by
    intro l
    induction l with
    | nil => exact fun h => absurd rfl h
    | cons a l ih =>
      intro _
      by_cases hl : l = []
      · subst hl; exact ⟨a, by simp, by simp⟩
      · obtain ⟨y, hy, hm⟩ := ih hl
        by_cases hay : L a ≤ L y
        · exact ⟨y, by simp [hy], fun x h => by
            rcases List.mem_cons.mp h with rfl | h
            · exact hay
            · exact hm x h⟩
        · exact ⟨a, by simp, fun x h => by
            rcases List.mem_cons.mp h with rfl | h
            · exact Nat.le_refl _
            · have := hm x h; omega⟩
  obtain ⟨y, hy, hm⟩ := hmax _ hne
  refine ⟨y, hy, hm, Nat.le_antisymm ?_ (hx y hy).2⟩
  exact (v.layer e he).2 _ (.step ⟨p e, e⟩ hc rfl fun x h =>
    ((v.layer x (hx x h).1).1.mono (hm x h)))

/-- What `layer` in CheckCombo returns when it isn't `noLayer`: max over the stored parents + 1.
Parents that aren't a combo are ignored -/
inductive CheckLayer (S : α → Prop) (C : Combo α → Prop) (p : α → List α) : α → Nat → Prop
  | start {e} : S e → CheckLayer S C p e 0
  | step {e y n} (f : α → Nat) : ¬ S e → C ⟨p e, e⟩ → y ∈ p e → CheckLayer S C p y n →
      (∀ x ∈ p e, CheckLayer S C p x (f x)) → (∀ x ∈ p e, f x ≤ n) → CheckLayer S C p e (n+1)

/-- Never says an element that can't be made has a layer -/
theorem checkLayer_der {e n} (h : CheckLayer S C p e n) : Der S C e := by
  suffices D S C n e from ⟨n, this⟩
  induction h with
  | start hs => exact .start hs
  | @step e y n f _ hc _ _ _ hle _ ihx => exact .step ⟨p e, e⟩ hc rfl fun x hx => (ihx x hx).mono (hle x hx)

theorem checkLayer_eq (v : Valid S C p L) {e n} (h : CheckLayer S C p e n) : L e = n := by
  induction h with
  | start hs => exact Nat.le_zero.mp ((v.layer _ ⟨0, .start hs⟩).2 0 (.start hs))
  | @step e y n f hs hc hy hyn hx hle ihy ihx =>
    have he : Der S C e := checkLayer_der (.step f hs hc hy hyn hx hle)
    have hlt := ((v.combo e he hs).2 y hy).2
    refine Nat.le_antisymm ?_ (by omega)
    exact (v.layer e he).2 _ (.step ⟨p e, e⟩ hc rfl fun x h =>
      ((v.layer x (checkLayer_der (hx x h))).1).mono (ihx x h ▸ hle x h))

theorem max_exists (L : α → Nat) : ∀ l : List α, l ≠ [] → ∃ y ∈ l, ∀ x ∈ l, L x ≤ L y := by
  intro l
  induction l with
  | nil => exact fun h => absurd rfl h
  | cons a l ih =>
    intro _
    by_cases hl : l = []
    · subst hl; exact ⟨a, by simp, by simp⟩
    · obtain ⟨y, hy, hm⟩ := ih hl
      by_cases hay : L a ≤ L y
      · exact ⟨y, by simp [hy], fun x h => by
          rcases List.mem_cons.mp h with rfl | h
          · exact hay
          · exact hm x h⟩
      · exact ⟨a, by simp, fun x h => by
          rcases List.mem_cons.mp h with rfl | h
          · exact Nat.le_refl _
          · have := hm x h; omega⟩

/-- Everything that can be made gets its layer, so no layer means it can't be made -/
theorem checkLayer_all (hne : ∀ c, C c → c.els ≠ []) (v : Valid S C p L) :
    ∀ n e, Der S C e → L e ≤ n → CheckLayer S C p e (L e) := by
  intro n
  induction n with
  | zero =>
    intro e he h
    by_cases hs : S e
    · have : L e = 0 := by omega
      rw [this]; exact .start hs
    · obtain ⟨hc, hx⟩ := v.combo e he hs
      obtain ⟨y, hy, _⟩ := max_exists L (p e) (hne _ hc)
      have := (hx y hy).2
      omega
  | succ n ih =>
    intro e he h
    by_cases hs : S e
    · rw [checkLayer_eq v (.start hs)]; exact .start hs
    · obtain ⟨hc, hx⟩ := v.combo e he hs
      obtain ⟨y, hy, hm⟩ := max_exists L (p e) (hne _ hc)
      have hall : ∀ x ∈ p e, CheckLayer S C p x (L x) := fun x h1 =>
        ih x (hx x h1).1 (by have := (hx x h1).2; omega)
      have hl := CheckLayer.step L hs hc hy (hall y hy) hall hm
      rw [checkLayer_eq v hl]; exact hl

/-! ## The whole system, including rows of elements that can't be made -/

/-- What has to be true in the DB: lowest layers & no loops (`tree`), and right tree sizes (`size`) -/
structure GoodW (S : α → Prop) (E : α → Prop) (C : Combo α → Prop) (p : α → List α) (ts : α → Nat) : Prop where
  made : ∀ e, Der S C e → E e
  closed : ∀ e, E e → ∀ x ∈ p e, E x
  tree : ∃ L, Valid S C p L
  size : ∀ e, E e → Count (Reach p e) (ts e)

/-- elemCreate, existing element & CheckCombo is false: only insert the combo -/
theorem goodW_worse (c : Combo α) (g : GoodW S E C p ts)
    (h : (∃ x ∈ c.els, ¬ Der S C x) ∨
      (Der S C c.res ∧ ∀ L, Valid S C p L → ∃ y ∈ c.els, L c.res ≤ L y + 1)) :
    GoodW S E (fun k => C k ∨ k = c) p ts := by
  obtain ⟨L, v⟩ := g.tree
  have hc : ∀ n, (∀ x ∈ c.els, D S C n x) → D S C (n+1) c.res := by
    rcases h with ⟨x, hx, hn⟩ | ⟨hr, h⟩
    · exact fun n hall => absurd ⟨n, hall x hx⟩ hn
    · obtain ⟨y, hy, hle⟩ := h L v
      exact insert_check c v hr hy hle
  exact ⟨fun e ⟨n, hn⟩ => g.made e ⟨n, (insert_layers c hc).mp hn⟩, g.closed, ⟨L, insert_valid c v hc⟩, g.size⟩

/-- elemCreate, new element: insert it with the combo as parents & 1 + the size of the combo's trees -/
theorem goodW_new [DecidableEq α] (c : Combo α) (g : GoodW S E C p ts) (hnew : ¬ E c.res)
    (hS : ∀ s, S s → E s) (hrows : ∀ k, C k → E k.res ∧ ∀ x ∈ k.els, E x)
    (hne : c.els ≠ []) (hels : ∀ x ∈ c.els, E x) {n}
    (hn : Count (fun y => ∃ x ∈ c.els, Reach p x y) n) :
    GoodW S (fun e => E e ∨ e = c.res) (fun k => C k ∨ k = c)
      (fun e => if e = c.res then c.els else p e) (fun e => if e = c.res then n+1 else ts e) := by
  obtain ⟨L, v⟩ := g.tree
  have hEr : ∀ {e y}, Reach p e y → E e → E y := by
    intro e y h
    induction h with
    | refl => exact id
    | step hx _ ih => exact fun he => ih (g.closed _ he _ hx)
  have hreach : ∀ {e}, E e → ∀ y,
      Reach (fun e => if e = c.res then c.els else p e) e y ↔ Reach p e y := by
    intro e he y
    refine same_tree fun x hx => ?_
    have : x ≠ c.res := fun h => hnew (h ▸ hEr hx he)
    simp only [this, ite_false]
  refine ⟨?_, ?_, ?_, ?_⟩
  · rintro e ⟨m, h⟩
    cases h with
    | start hs => exact .inl (hS _ hs)
    | step k hk hr _ =>
      subst hr
      rcases hk with hk | rfl
      · exact .inl (hrows k hk).1
      · exact .inr rfl
  · intro e he x hx
    by_cases h : e = c.res
    · simp only [h, ite_true] at hx; exact .inl (hels x hx)
    · simp only [h, ite_false] at hx; exact .inl (g.closed e (he.resolve_right h) x hx)
  · by_cases hd : ∀ x ∈ c.els, Der S C x
    · obtain ⟨y, hy, hm⟩ := max_exists L _ hne
      exact ⟨_, new_element c v (fun h => hnew (hS _ h))
        (fun k hk => ⟨fun h => hnew (h ▸ (hrows k hk).1), fun h => hnew ((hrows k hk).2 _ h)⟩) hd hy hm⟩
    · have hx : ∃ x ∈ c.els, ¬ Der S C x := by
        apply Classical.byContradiction
        intro h; exact hd fun x hx => Classical.byContradiction fun hn => h ⟨x, hx, hn⟩
      have hc : ∀ n, (∀ x ∈ c.els, D S C n x) → D S C (n+1) c.res := by
        obtain ⟨x, hx, hn⟩ := hx
        exact fun n hall => absurd ⟨n, hall x hx⟩ hn
      have v2 := insert_valid c v hc
      have hEd : ∀ e, Der S (fun k => C k ∨ k = c) e → e ≠ c.res := by
        rintro e ⟨m, hm⟩ rfl
        exact hnew (g.made _ ⟨m, (insert_layers c hc).mp hm⟩)
      refine ⟨L, v2.layer, fun e hs => ?_, fun e he hs => ?_⟩
      · have : e ≠ c.res := fun h => hnew (h ▸ hS e hs)
        simp only [this, ite_false]; exact v.start e hs
      · simp only [hEd e he, ite_false]; exact v2.combo e he hs
  · intro e he
    by_cases h : e = c.res
    · subst h
      simp only [ite_true]
      obtain ⟨l, hnd, hmem, hlen⟩ := hn
      refine ⟨c.res :: l, List.nodup_cons.mpr ⟨fun hin => ?_, hnd⟩, fun x => ?_, by simp [hlen]⟩
      · obtain ⟨x, hx, hr⟩ := (hmem _).mp hin
        exact hnew (hEr hr (hels x hx))
      · rw [List.mem_cons, hmem, tree_union]
        simp only [ite_true]
        exact or_congr Iff.rfl ⟨fun ⟨z, hz, hr⟩ => ⟨z, hz, (hreach (hels z hz) x).mpr hr⟩,
          fun ⟨z, hz, hr⟩ => ⟨z, hz, (hreach (hels z hz) x).mp hr⟩⟩
    · simp only [h, ite_false]
      have he' : E e := he.resolve_right h
      exact (g.size e he').congr fun y => (hreach he' y).symm

/-- What RecalcTree does. `order` = treeLayers, `p'` & `ts'` = what's in the DB after -/
def Recalc [DecidableEq α] (S E : α → Prop) (C : Combo α → Prop) (p p' : α → List α) (ts' : α → Nat) : Prop :=
  ∃ order : List (α × Nat), Queue S C order [] ∧
    -- Picks any combo from the lowest layer
    (∀ e n, (e, n) ∈ order → ¬ S e → C ⟨p' e, e⟩ ∧ ∀ x ∈ p' e, ∃ m, (x, m) ∈ order ∧ m < n) ∧
    -- Starters & elements that can't be made keep their parents
    (∀ e, S e ∨ e ∉ order.map Prod.fst → p' e = p e) ∧
    (∀ e, E e → ∃ tree, Visit p' e tree ∧ ts' e = tree.length)

/-- Needs nothing from the old tree sizes, so it also fixes wrong ones -/
theorem goodW_recalc [DecidableEq α] (hne : ∀ c, C c → c.els ≠ []) (h : Recalc S E C p p' ts')
    (hE : ∀ e, Der S C e → E e) (hrows : ∀ k, C k → ∀ x ∈ k.els, E x)
    (hcl : ∀ e, E e → ∀ x ∈ p e, E x) (hstart : ∀ e, S e → p e = []) : GoodW S E C p' ts' := by
  obtain ⟨order, hq, hpick, hkeep, hcount⟩ := h
  obtain ⟨_, hder⟩ := queue_correct hne hq
  have hstart' : ∀ e, S e → p' e = [] := fun e hs => (hkeep e (.inl hs)).trans (hstart e hs)
  obtain ⟨L, v⟩ := recalc_valid hne hq hstart' hpick
  refine ⟨hE, fun e he x hx => ?_, ⟨L, v⟩, fun e he => ?_⟩
  · by_cases hm : S e ∨ e ∉ order.map Prod.fst
    · rw [hkeep e hm] at hx; exact hcl e he x hx
    · have hs : ¬ S e := fun h => hm (.inl h)
      have hd := (hder e).mp (Classical.byContradiction fun h => hm (.inr h))
      exact hrows _ (v.combo e hd hs).1 x hx
  · obtain ⟨tree, hv, hl⟩ := hcount e he
    rw [hl]
    exact visit_correct hv

structure DB (α : Type) where
  E : α → Prop
  C : Combo α → Prop
  p : α → List α
  ts : α → Nat

/-- Every way the bot changes combos & trees -/
inductive Step [DecidableEq α] (S : α → Prop) : DB α → DB α → Prop
  /-- elemCreate, new element. `n` = distinct elements in the trees of the combo -/
  | newElement {d : DB α} (c : Combo α) (n : Nat) : ¬ d.E c.res → c.els ≠ [] → (∀ x ∈ c.els, d.E x) →
      Count (fun y => ∃ x ∈ c.els, Reach d.p x y) n →
      Step S d ⟨fun e => d.E e ∨ e = c.res, fun k => d.C k ∨ k = c,
        fun e => if e = c.res then c.els else d.p e, fun e => if e = c.res then n+1 else d.ts e⟩
  /-- elemCreate, CheckCombo is false since something in the combo has no layer -/
  | cantMake {d : DB α} (c : Combo α) : d.E c.res → c.els ≠ [] → (∀ x ∈ c.els, d.E x) →
      (∃ x ∈ c.els, ∀ n, ¬ CheckLayer S d.C d.p x n) → Step S d { d with C := fun k => d.C k ∨ k = c }
  /-- elemCreate, CheckCombo is false since it isn't less layers. `m` = highest layer in the combo, `curr` = layer of the result -/
  | notBetter {d : DB α} (c : Combo α) {curr m : Nat} {y : α} : d.E c.res → c.els ≠ [] → (∀ x ∈ c.els, d.E x) →
      y ∈ c.els → CheckLayer S d.C d.p c.res curr → CheckLayer S d.C d.p y m → curr ≤ m + 1 →
      Step S d { d with C := fun k => d.C k ∨ k = c }
  /-- elemCreate, CheckCombo is true (true for any result of CheckCombo) -/
  | better {d : DB α} (c : Combo α) {p' : α → List α} {ts' : α → Nat} :
      d.E c.res → c.els ≠ [] → (∀ x ∈ c.els, d.E x) →
      Recalc S d.E (fun k => d.C k ∨ k = c) d.p p' ts' →
      Step S d ⟨d.E, fun k => d.C k ∨ k = c, p', ts'⟩
  /-- DeleteCombo, when RecalcTree is true. When false nothing is saved -/
  | delete {d : DB α} (c : Combo α) {p' : α → List α} {ts' : α → Nat} :
      Der S (fun k => d.C k ∧ k ≠ c) c.res → Recalc S d.E (fun k => d.C k ∧ k ≠ c) d.p p' ts' →
      Step S d ⟨d.E, fun k => d.C k ∧ k ≠ c, p', ts'⟩

/-- When CheckCombo isn't true, it's always `cantMake` or `notBetter`, whatever the stored parents are:
if the result has no layer but the combo does then the combo has fewer layers -/
theorem check_covers {d : DB α} (c : Combo α) (hc : c.els ≠ []) :
    (∃ x ∈ c.els, ∀ n, ¬ CheckLayer S d.C d.p x n) ∨
    ∃ f : α → Nat, (∀ x ∈ c.els, CheckLayer S d.C d.p x (f x)) ∧ ∃ y ∈ c.els, (∀ x ∈ c.els, f x ≤ f y) ∧
      ((∃ curr, CheckLayer S d.C d.p c.res curr ∧ curr ≤ f y + 1) ∨
       (∀ curr, CheckLayer S d.C d.p c.res curr → f y + 1 < curr)) := by
  by_cases h : ∃ x ∈ c.els, ∀ n, ¬ CheckLayer S d.C d.p x n
  · exact .inl h
  · have hall : ∀ x, ∃ n, x ∈ c.els → CheckLayer S d.C d.p x n := fun x =>
      Classical.byContradiction fun hn => by
        by_cases hx : x ∈ c.els
        · exact h ⟨x, hx, fun n hl => hn ⟨n, fun _ => hl⟩⟩
        · exact hn ⟨0, fun h => absurd h hx⟩
    refine .inr ⟨fun x => Classical.choose (hall x), fun x hx => Classical.choose_spec (hall x) hx, ?_⟩
    obtain ⟨y, hy, hm⟩ := max_exists (fun x => Classical.choose (hall x)) c.els hc
    refine ⟨y, hy, hm, ?_⟩
    by_cases hb : ∃ curr, CheckLayer S d.C d.p c.res curr ∧ curr ≤ Classical.choose (hall y) + 1
    · exact .inl hb
    · exact .inr fun curr h => Nat.lt_of_not_le fun hle => hb ⟨curr, h, hle⟩

inductive Steps [DecidableEq α] (S : α → Prop) : DB α → DB α → Prop
  | none {d} : Steps S d d
  | more {a b c} : Steps S a b → Step S b c → Steps S a c

structure Ok (S : α → Prop) (d : DB α) : Prop where
  good : GoodW S d.E d.C d.p d.ts
  starters : ∀ s, S s → d.E s
  rows : ∀ k, d.C k → d.E k.res ∧ ∀ x ∈ k.els, d.E x
  nonempty : ∀ k, d.C k → k.els ≠ []

theorem step_ok [DecidableEq α] {a b : DB α} (h : Ok S a) (hs : Step S a b) : Ok S b := by
  obtain ⟨g, hS, hrows, hne⟩ := h
  have hv := g.tree
  obtain ⟨L, v⟩ := hv
  cases hs with
  | newElement c n hnew hc hels hn =>
    refine ⟨goodW_new c g hnew hS hrows hc hels hn, fun s h => .inl (hS s h), ?_, ?_⟩
    · rintro k (hk | rfl)
      · exact ⟨.inl (hrows k hk).1, fun x hx => .inl ((hrows k hk).2 x hx)⟩
      · exact ⟨.inr rfl, fun x hx => .inl (hels x hx)⟩
    · exact fun k hk => hk.elim (fun hk => hne k hk) fun hk => hk ▸ hc
  | cantMake c hr hc hels hx =>
    obtain ⟨x, hx, hn⟩ := hx
    refine ⟨goodW_worse c g (.inl ⟨x, hx, fun h => hn _ (checkLayer_all hne v _ x h (Nat.le_refl _))⟩), hS, ?_, ?_⟩
    · exact fun k hk => hk.elim (fun hk => hrows k hk) fun hk => (by subst hk; exact ⟨hr, hels⟩)
    · exact fun k hk => hk.elim (fun hk => hne k hk) fun hk => hk ▸ hc
  | @notBetter c curr m y hr hc hels hy h1 h2 hle =>
    refine ⟨goodW_worse c g (.inr ⟨checkLayer_der h1, fun L v => ⟨y, hy, ?_⟩⟩), hS, ?_, ?_⟩
    · rw [checkLayer_eq v h1, checkLayer_eq v h2]; exact hle
    · exact fun k hk => hk.elim (fun hk => hrows k hk) fun hk => (by subst hk; exact ⟨hr, hels⟩)
    · exact fun k hk => hk.elim (fun hk => hne k hk) fun hk => hk ▸ hc
  | @better c p' ts' hr hc hels hrec =>
    have hrows' : ∀ k, a.C k ∨ k = c → a.E k.res ∧ ∀ x ∈ k.els, a.E x := by
      exact fun k hk => hk.elim (fun hk => hrows k hk) fun hk => (by subst hk; exact ⟨hr, hels⟩)
    have hne' : ∀ k, a.C k ∨ k = c → k.els ≠ [] := by exact fun k hk => hk.elim (fun hk => hne k hk) fun hk => hk ▸ hc
    refine ⟨goodW_recalc hne' hrec ?_ (fun k hk => (hrows' k hk).2) g.closed v.start, hS, hrows', hne'⟩
    rintro e ⟨n, h⟩
    cases h with
    | start hs => exact hS _ hs
    | step k hk hkr _ => subst hkr; exact (hrows' k hk).1
  | @delete c p' ts' _ hrec =>
    refine ⟨goodW_recalc (fun k hk => hne k hk.1) hrec ?_ (fun k hk => (hrows k hk.1).2) g.closed v.start,
      hS, fun k hk => hrows k hk.1, fun k hk => hne k hk.1⟩
    exact fun e ⟨n, hn⟩ => g.made e ⟨n, hn.sub fun _ h => h.1⟩

/-- A new guild (check.go) -/
def newGuild (S : α → Prop) : DB α := ⟨S, fun _ => False, fun _ => [], fun _ => 1⟩

theorem newGuild_ok : Ok S (newGuild S) := by
  have hd : ∀ {n e}, D S (fun _ => False) n e → S e := fun h => by
    cases h with
    | start hs => exact hs
    | step c hc => exact hc.elim
  refine ⟨⟨fun e ⟨n, h⟩ => hd h, fun _ _ _ hx => (by cases hx), ⟨fun _ => 0, ?_, fun _ _ => rfl, ?_⟩, ?_⟩,
    fun _ h => h, fun _ h => h.elim, fun _ h => h.elim⟩
  · exact fun e ⟨n, h⟩ => ⟨.start (hd h), fun _ _ => Nat.zero_le _⟩
  · exact fun e ⟨n, h⟩ hs => absurd (hd h) hs
  · intro e _
    refine ⟨[e], by simp, fun x => ?_, rfl⟩
    rw [List.mem_singleton]
    exact ⟨fun h => h ▸ .refl, fun h => by cases h with | refl => rfl | step hx _ => cases hx⟩

/-- Deleting never makes another element impossible to make -/
theorem delete_makes_all [DecidableEq α] (d : DB α) (c : Combo α)
    (h : Der S (fun k => d.C k ∧ k ≠ c) c.res) {e} (he : Der S d.C e) :
    Der S (fun k => d.C k ∧ k ≠ c) e := delete_keeps c h he

/-- After any changes to a guild that was right: every treesize is right, every tree has the lowest
layers any choice of parents could give, and no element that can be made is in its own tree -/
theorem always_right [DecidableEq α] {a d : DB α} (ha : Ok S a) (h : Steps S a d) :
    (∀ e, d.E e → Count (Reach d.p e) (d.ts e)) ∧
    (∀ e, Der S d.C e → ∃ n, D S (fun c => d.C c ∧ c.els = d.p c.res) n e ∧
      ∀ (q : α → List α) m, D S (fun c => d.C c ∧ c.els = q c.res) m e → n ≤ m) ∧
    (∀ e, Der S d.C e → ∀ x ∈ d.p e, ¬ Reach d.p x e) := by
  have hok : Ok S d := by
    induction h with
    | none => exact ha
    | more _ hs ih => exact step_ok ih hs
  obtain ⟨L, v⟩ := hok.good.tree
  exact ⟨hok.good.size, fun e he => ⟨L e, stored_tree_layers v (L e) e (Nat.le_refl _) he,
    fun q m hm => no_shallower_tree v q hm⟩, fun e he x hx => no_loops v he hx⟩

/-- ...which includes every new guild -/
theorem always_right_new [DecidableEq α] {d : DB α} (h : Steps S (newGuild S) d) :
    ∀ e, d.E e → Count (Reach d.p e) (d.ts e) := (always_right newGuild_ok h).1

/-! ## The recalc tool (eod/tools/recalc) -/

/-- One time through the combos. First list = combos gone through, last = elements in `best` -/
inductive Pass [DecidableEq α] (done : α → Prop) (p : α → List α) (ts : α → Nat) :
    List (Combo α) → (α → List α) → (α → Nat) → List α → Prop
  | start : Pass done p ts [] p ts []
  | skip {cs p' ts' f} (c : Combo α) : Pass done p ts cs p' ts' f →
      (done c.res ∨ ∃ x ∈ c.els, ¬ done x) → Pass done p ts (c :: cs) p' ts' f
  | worse {cs p' ts' f counted n} (c : Combo α) : Pass done p ts cs p' ts' f →
      ¬ done c.res → (∀ x ∈ c.els, done x) → Calc p' c.els [] counted n →
      c.res ∈ f → ts' c.res ≤ 1 + n → Pass done p ts (c :: cs) p' ts' f
  | take {cs p' ts' f counted n} (c : Combo α) : Pass done p ts cs p' ts' f →
      ¬ done c.res → (∀ x ∈ c.els, done x) → Calc p' c.els [] counted n →
      (c.res ∈ f → 1 + n < ts' c.res) →
      Pass done p ts (c :: cs) (fun e => if e = c.res then c.els else p' e)
        (fun e => if e = c.res then 1 + n else ts' e) (c.res :: f)

structure PassInv (done : α → Prop) (p : α → List α) (ts : α → Nat) (cs : List (Combo α))
    (p' : α → List α) (ts' : α → Nat) (f : List α) : Prop where
  found : ∀ e ∈ f, ¬ done e ∧ ⟨p' e, e⟩ ∈ cs ∧ (∀ x ∈ p' e, done x) ∧
    ∃ n, ts' e = 1 + n ∧ Count (fun y => ∃ x ∈ p' e, Reach p x y) n
  same : ∀ e, e ∉ f → p' e = p e ∧ ts' e = ts e
  ready : ∀ c ∈ cs, ¬ done c.res → (∀ x ∈ c.els, done x) → c.res ∈ f

/-- Trees of done elements only have done elements, so they don't change during a pass -/
theorem done_tree {done : α → Prop} (hcl : ∀ x, done x → ∀ y ∈ p x, done y)
    (hsame : ∀ x, done x → p' x = p x) {x} (hx : done x) {y} : Reach p' x y ↔ Reach p x y := by
  refine same_tree fun z hr => hsame z ?_
  induction hr with
  | refl => exact hx
  | step h _ ih => exact ih (hcl _ hx _ h)

theorem done_reach {done : α → Prop} (hcl : ∀ x, done x → ∀ y ∈ p x, done y) {x y}
    (hr : Reach p x y) : done x → done y := by
  induction hr with
  | refl => exact id
  | step h _ ih => exact fun hx => ih (hcl _ hx _ h)

theorem pass_inv [DecidableEq α] {done : α → Prop} {cs : List (Combo α)} {f : List α}
    (hcl : ∀ x, done x → ∀ y ∈ p x, done y) (h : Pass done p ts cs p' ts' f) :
    PassInv done p ts cs p' ts' f := by
  induction h with
  | start => exact ⟨fun _ h => (by cases h), fun _ _ => ⟨rfl, rfl⟩, fun _ h => (by cases h)⟩
  | @skip cs p' ts' f c _ hs ih =>
    refine ⟨fun e he => ?_, ih.same, fun k hk hr hx => ?_⟩
    · obtain ⟨h1, h2, h3⟩ := ih.found e he
      exact ⟨h1, List.mem_cons_of_mem _ h2, h3⟩
    · rcases List.mem_cons.mp hk with rfl | hk
      · rcases hs with h | ⟨x, h, hn⟩
        · exact absurd h hr
        · exact absurd (hx x h) hn
      · exact ih.ready k hk hr hx
  | @worse cs p' ts' f counted n c _ _ _ _ hf _ ih =>
    refine ⟨fun e he => ?_, ih.same, fun k hk hr hx => ?_⟩
    · obtain ⟨h1, h2, h3⟩ := ih.found e he
      exact ⟨h1, List.mem_cons_of_mem _ h2, h3⟩
    · rcases List.mem_cons.mp hk with rfl | hk
      · exact hf
      · exact ih.ready k hk hr hx
  | @take cs p' ts' f counted n c _ hn hx hc _ ih =>
    have hsame : ∀ x, done x → p' x = p x := fun x hx => (ih.same x fun hf => (ih.found x hf).1 hx).1
    refine ⟨fun e he => ?_, fun e he => ?_, fun k hk hr hx => ?_⟩
    · by_cases h : e = c.res
      · subst h
        simp only [ite_true]
        exact ⟨hn, List.mem_cons_self, hx, n, rfl, (calc_correct hc).congr fun y =>
          ⟨fun ⟨x, h, hr⟩ => ⟨x, h, (done_tree hcl hsame (hx x h)).mp hr⟩,
           fun ⟨x, h, hr⟩ => ⟨x, h, (done_tree hcl hsame (hx x h)).mpr hr⟩⟩⟩
      · simp only [h, ite_false]
        obtain ⟨h1, h2, h3⟩ := ih.found e ((List.mem_cons.mp he).resolve_left h)
        exact ⟨h1, List.mem_cons_of_mem _ h2, h3⟩
    · have h1 : e ≠ c.res := fun h => he (h ▸ List.mem_cons_self)
      simp only [h1, ite_false]
      exact ih.same e fun h => he (List.mem_cons_of_mem _ h)
    · rcases List.mem_cons.mp hk with rfl | hk
      · exact List.mem_cons_self
      · exact List.mem_cons_of_mem _ (ih.ready k hk hr hx)

/-- Every pass so far. `done` = elements with a layer, starts as starters -/
inductive Passes [DecidableEq α] (S : α → Prop) (cs : List (Combo α)) (p : α → List α) (ts : α → Nat) :
    (α → Prop) → (α → List α) → (α → Nat) → Prop
  | start : Passes S cs p ts S p ts
  | pass {done p1 ts1 p2 ts2 f} : Passes S cs p ts done p1 ts1 → Pass done p1 ts1 cs p2 ts2 f →
      Passes S cs p ts (fun e => done e ∨ e ∈ f) p2 ts2

structure PassesInv (S : α → Prop) (cs : List (Combo α)) (p : α → List α)
    (k : Nat) (done : α → Prop) (p' : α → List α) (ts' : α → Nat) : Prop where
  layer : ∀ e, done e ↔ D S (· ∈ cs) k e
  start : ∀ e, S e → p' e = []
  combo : ∀ e, done e → ¬ S e → ⟨p' e, e⟩ ∈ cs ∧ ∃ m, m < k ∧ ¬ D S (· ∈ cs) m e ∧ ∀ x ∈ p' e, D S (· ∈ cs) m x
  size : ∀ e, done e → Count (Reach p' e) (ts' e)
  same : ∀ e, ¬ done e → p' e = p e

/-- After `k` passes everything that can be made in `k` layers is done, and right -/
theorem passes_inv [DecidableEq α] {cs : List (Combo α)} {done : α → Prop}
    (hstart : ∀ e, S e → p e = []) (hsize : ∀ e, S e → ts e = 1)
    (h : Passes S cs p ts done p' ts') : ∃ k, PassesInv S cs p k done p' ts' := by
  induction h with
  | start =>
    refine ⟨0, fun e => ⟨.start, fun h => (by cases h; assumption)⟩, hstart, fun e h hn => absurd h hn, fun e h => ?_, fun _ _ => rfl⟩
    rw [hsize e h]
    refine ⟨[e], by simp, fun y => ?_, rfl⟩
    rw [List.mem_singleton]
    refine ⟨fun h => h ▸ .refl, fun hr => ?_⟩
    cases hr with
    | refl => rfl
    | step hx _ => rw [hstart e h] at hx; cases hx
  | @pass done p1 ts1 p2 ts2 f _ hp ih =>
    obtain ⟨k, i⟩ := ih
    have hcl : ∀ x, done x → ∀ y ∈ p1 x, done y := by
      intro x hx y hy
      by_cases hs : S x
      · rw [i.start x hs] at hy; cases hy
      · obtain ⟨_, m, hm, _, h⟩ := i.combo x hx hs
        exact (i.layer y).mpr ((h y hy).mono (by omega))
    have q := pass_inv hcl hp
    have hsame : ∀ x, done x → p2 x = p1 x ∧ ts2 x = ts1 x := fun x hx =>
      q.same x fun hf => (q.found x hf).1 hx
    refine ⟨k+1, fun e => ⟨?_, fun hd => ?_⟩, fun e hs => ?_, fun e he hs => ?_, fun e he => ?_, fun e he => ?_⟩
    · rintro (h | h)
      · exact ((i.layer e).mp h).mono (by omega)
      · obtain ⟨_, h2, h3, _⟩ := q.found e h
        exact .step _ h2 rfl fun x hx => (i.layer x).mp (h3 x hx)
    · by_cases hdn : done e
      · exact .inl hdn
      · cases hd with
        | start hs => exact absurd ((i.layer e).mpr (.start hs)) hdn
        | step c hc hr hx =>
          subst hr
          exact .inr (q.ready c hc hdn fun x h => (i.layer x).mpr (hx x h))
    · rw [(hsame e ((i.layer e).mpr (.start hs))).1]; exact i.start e hs
    · by_cases hdn : done e
      · rw [(hsame e hdn).1]
        obtain ⟨h1, m, h2, h3⟩ := i.combo e hdn hs
        exact ⟨h1, m, by omega, h3⟩
      · obtain ⟨_, h2, h3, _⟩ := q.found e (he.resolve_left hdn)
        exact ⟨h2, k, by omega, fun h => hdn ((i.layer e).mpr h), fun x hx => (i.layer x).mp (h3 x hx)⟩
    · by_cases hdn : done e
      · rw [(hsame e hdn).2]
        exact (i.size e hdn).congr fun y => (done_tree hcl (fun x hx => (hsame x hx).1) hdn).symm
      · obtain ⟨_, _, h3, n, hn, l, hnd, hm, hl⟩ := q.found e (he.resolve_left hdn)
        rw [hn]
        refine ⟨e :: l, List.nodup_cons.mpr ⟨fun h => ?_, hnd⟩, fun y => ?_, by simp only [List.length_cons]; omega⟩
        · obtain ⟨x, hx, hr⟩ := (hm e).mp h
          exact hdn (done_reach hcl hr (h3 x hx))
        · rw [List.mem_cons, hm, tree_union]
          exact or_congr Iff.rfl
            ⟨fun ⟨x, hx, hr⟩ => ⟨x, hx, (done_tree hcl (fun x hx => (hsame x hx).1) (h3 x hx)).mpr hr⟩,
             fun ⟨x, hx, hr⟩ => ⟨x, hx, (done_tree hcl (fun x hx => (hsame x hx).1) (h3 x hx)).mp hr⟩⟩
    · rw [(q.same e fun h => he (.inr h)).1]; exact i.same e fun h => he (.inl h)

/-- RecalcGuild: passes until one finds nothing, then counts the elements that can't be made -/
def Tool [DecidableEq α] (S E : α → Prop) (cs : List (Combo α)) (p : α → List α) (ts : α → Nat)
    (p' : α → List α) (ts' : α → Nat) : Prop :=
  ∃ done p1 ts1 ts2, Passes S cs p ts done p1 ts1 ∧ Pass done p1 ts1 cs p' ts2 [] ∧
    (∀ e, done e → ts' e = ts2 e) ∧
    (∀ e, E e → ¬ done e → ∃ counted, Calc p' [e] [] counted (ts' e))

/-- The recalc tool makes everything right. The old parents & tree sizes can be anything (loops too),
except starters which need no parents & a tree size of 1 -/
theorem tool_ok [DecidableEq α] {cs : List (Combo α)} (h : Tool S E cs p ts p' ts')
    (hne : ∀ c ∈ cs, c.els ≠ []) (hS : ∀ e, S e → E e)
    (hrows : ∀ c ∈ cs, E c.res ∧ ∀ x ∈ c.els, E x) (hcl : ∀ e, E e → ∀ x ∈ p e, E x)
    (hstart : ∀ e, S e → p e = []) (hsize : ∀ e, S e → ts e = 1) :
    Ok S ⟨E, (· ∈ cs), p', ts'⟩ := by
  obtain ⟨done, p1, ts1, ts2, hp, hlast, hts, hcount⟩ := h
  obtain ⟨k, i⟩ := passes_inv hstart hsize hp
  have hcl1 : ∀ x, done x → ∀ y ∈ p1 x, done y := by
    intro x hx y hy
    by_cases hs : S x
    · rw [i.start x hs] at hy; cases hy
    · obtain ⟨_, m, hm, _, h⟩ := i.combo x hx hs
      exact (i.layer y).mpr ((h y hy).mono (by omega))
  have q := pass_inv hcl1 hlast
  have hp' : p' = p1 := funext fun e => (q.same e (by simp)).1
  have ht2 : ts2 = ts1 := funext fun e => (q.same e (by simp)).2
  subst hp' ht2
  -- Nothing found in the last pass, so everything that can be made is done
  have hall : ∀ n e, D S (· ∈ cs) n e → done e := by
    intro n e h
    induction h with
    | start hs => exact (i.layer _).mpr (.start hs)
    | step c hc hr _ ih =>
      subst hr
      exact Classical.byContradiction fun hn => absurd (q.ready c hc hn ih) (by simp)
  have hder : ∀ e, Der S (· ∈ cs) e ↔ done e := fun e =>
    ⟨fun ⟨n, h⟩ => hall n e h, fun h => ⟨k, (i.layer e).mp h⟩⟩
  have hE : ∀ e, Der S (· ∈ cs) e → E e := by
    rintro e ⟨n, h⟩
    cases h with
    | start hs => exact hS e hs
    | step c hc hr _ => subst hr; exact (hrows c hc).1
  have hL : ∀ e, ∃ n, Der S (· ∈ cs) e → Layer S (· ∈ cs) e n := fun e =>
    (Classical.em (Der S (· ∈ cs) e)).elim (fun h => (exists_layer h).imp fun _ hn _ => hn)
      fun h => ⟨0, fun he => absurd he h⟩
  refine ⟨⟨hE, fun e he x hx => ?_, ⟨fun e => Classical.choose (hL e), fun e => Classical.choose_spec (hL e),
    i.start, fun e he hs => ?_⟩, fun e he => ?_⟩, hS, hrows, hne⟩
  · by_cases hd : done e
    · by_cases hs : S e
      · have := i.start e hs; simp only [this] at hx; cases hx
      · exact (hrows _ (i.combo e hd hs).1).2 x hx
    · have := i.same e hd; simp only [this] at hx; exact hcl e he x hx
  · obtain ⟨h1, m, _, hn, hx⟩ := i.combo e ((hder e).mp he) hs
    refine ⟨h1, fun x h => ⟨⟨m, hx x h⟩, ?_⟩⟩
    have lx := (Classical.choose_spec (hL x) ⟨m, hx x h⟩).2 m (hx x h)
    have le := (Classical.choose_spec (hL e) he).1
    exact Nat.lt_of_le_of_lt lx (Nat.lt_of_not_le fun h => hn (le.mono h))
  · by_cases hd : done e
    · have := i.size e hd
      rw [← hts e hd] at this
      exact this
    · obtain ⟨_, hc⟩ := hcount e he hd
      exact (calc_correct hc).congr fun y => by simp

/-- Run the recalc tool once, and everything stays right after any changes -/
theorem always_right_recalc [DecidableEq α] {cs : List (Combo α)} {d : DB α} (h : Tool S E cs p ts p' ts')
    (hne : ∀ c ∈ cs, c.els ≠ []) (hS : ∀ e, S e → E e)
    (hrows : ∀ c ∈ cs, E c.res ∧ ∀ x ∈ c.els, E x) (hcl : ∀ e, E e → ∀ x ∈ p e, E x)
    (hstart : ∀ e, S e → p e = []) (hsize : ∀ e, S e → ts e = 1)
    (hs : Steps S ⟨E, (· ∈ cs), p', ts'⟩ d) :
    (∀ e, d.E e → Count (Reach d.p e) (d.ts e)) ∧
    (∀ e, Der S d.C e → ∃ n, D S (fun c => d.C c ∧ c.els = d.p c.res) n e ∧
      ∀ (q : α → List α) m, D S (fun c => d.C c ∧ c.els = q c.res) m e → n ≤ m) ∧
    (∀ e, Der S d.C e → ∀ x ∈ d.p e, ¬ Reach d.p x e) :=
  always_right (tool_ok h hne hS hrows hcl hstart hsize) hs

end Tree

#print axioms Tree.always_right
#print axioms Tree.always_right_new
#print axioms Tree.tool_ok
#print axioms Tree.always_right_recalc
#print axioms Tree.deletable_iff
#print axioms Tree.recalc_pick
#print axioms Tree.queue_correct
#print axioms Tree.addedUp_exponential
