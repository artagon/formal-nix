import Spec

def main : IO Unit := do
  let s0 := Counter.init 3
  let s1 := Counter.step s0
  IO.println s!"counter: {s0.value} -> {s1.value} (limit {s1.limit})"
