class BoundedCounter {
  var value: nat
  const limit: nat

  ghost predicate Valid()
    reads this
  {
    limit > 0 && value <= limit
  }

  constructor (maxLimit: nat)
    requires maxLimit > 0
    ensures Valid()
    ensures value == 0
    ensures limit == maxLimit
  {
    limit := maxLimit;
    value := 0;
  }

  method Step()
    requires Valid()
    modifies this
    ensures Valid()
    ensures value == if old(value) < limit then old(value) + 1 else 0
  {
    if value < limit {
      value := value + 1;
    } else {
      value := 0;
    }
  }
}
