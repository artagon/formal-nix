method NextCounter(x: nat) returns (y: nat)
  requires x <= 3
  ensures y <= 3
  ensures y == if x < 3 then x + 1 else 0
{
  if x < 3 {
    y := x + 1;
  } else {
    y := 0;
  }
}
