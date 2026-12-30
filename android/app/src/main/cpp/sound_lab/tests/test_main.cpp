#include "test.h"
namespace verify { void playback(); }
int main() {
    std::setvbuf(stdout,nullptr,_IONBF,0);
    verify::responses();
    verify::modulation();
    verify::stability();
    verify::controls();
    verify::allocations();
    verify::playback();
    std::printf("PASS all suites, %llu guarded main-thread render calls\n",
        static_cast<unsigned long long>(verify::calls));
}
