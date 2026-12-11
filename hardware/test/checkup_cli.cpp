// Runs checkup.h on a computer. Reads "cell air amps start" once a second, prints the result.
#include <cstdio>
#include "../ev_monitor/checkup.h"
int main() {
  Checkup c;
  float cell, air, amps;
  int start;
  while (scanf("%f %f %f %d", &cell, &air, &amps, &start) == 4) {
    if (start) c.start();
    c.update(cell, air, amps);
    printf("%s %d %.5f %.6f %s\n", c.phaseName(), c.secondsLeft(), c.heating, c.cooling, c.verdictName());
  }
}
