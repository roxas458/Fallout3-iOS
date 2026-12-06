#include "TouchInput.h"
#include <stdio.h>
// The standalone input test deliberately does not link the guest heap.
// This diagnostic hook is unused by the fixture, but Darwin requires its symbol.
void gheap_report(void) {}
int main(void) {
    int passed=fo3_touch_selftest();
    printf("Touch input: %d/6\n",passed);
    return passed==6?0:1;
}
