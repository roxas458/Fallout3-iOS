#include "TouchInput.h"
#include <stdio.h>
int main(void) {
    int passed=fo3_touch_selftest();
    printf("Touch input: %d/6\n",passed);
    return passed==6?0:1;
}
