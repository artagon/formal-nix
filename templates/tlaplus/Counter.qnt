module Counter {
  var x: int

  action init = x' = 0

  action step = {
    if (x < 3) {
      x' = x + 1
    } else {
      x' = 0
    }
  }

  val inv = x >= 0 and x <= 3
}
