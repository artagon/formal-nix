namespace Counter

structure State where
  value : Nat
  limit : Nat
  inv : value <= limit
  deriving Repr

def init (limit : Nat) : State :=
  { value := 0, limit := limit, inv := Nat.zero_le limit }

def step (s : State) : State :=
  if h : s.value < s.limit then
    { value := s.value + 1, limit := s.limit, inv := Nat.succ_le_of_lt h }
  else
    { value := 0, limit := s.limit, inv := Nat.zero_le s.limit }

theorem init_value (limit : Nat) : (init limit).value = 0 := rfl

theorem step_limit (s : State) : (step s).limit = s.limit := by
  unfold step
  split <;> rfl

theorem step_preserves_bound (s : State) : (step s).value <= s.limit := by
  rw [← step_limit s]
  exact (step s).inv

end Counter
