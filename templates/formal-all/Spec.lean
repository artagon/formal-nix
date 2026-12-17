namespace FormalAll

def nextCounter (x : Nat) : Nat :=
  if x < 3 then x + 1 else 0

theorem nextCounter_bounded (x : Nat) (h : x <= 3) : nextCounter x <= 3 := by
  unfold nextCounter
  split
  · omega
  · decide

end FormalAll
