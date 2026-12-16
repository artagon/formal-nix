---- MODULE Counter ----
EXTENDS Naturals

VARIABLE
  \* @type: Int;
  x

Init == x = 0

Next == IF x < 3 THEN x' = x + 1 ELSE x' = 0

TypeOK == x \in {0, 1, 2, 3}

InRange == x >= 0 /\ x <= 3
====
