#include <mpv/client.h>
#include <cstdlib>
#include <iostream>
#include <string>
#include <unistd.h>

int main() {
    const char *homeEnv = std::getenv("HOME");
    if (!homeEnv || !*homeEnv) {
        std::cerr << "HOME is not set" << std::endl;
        return 1;
    }
    const std::string configDir = std::string(homeEnv) + "/.config/flex-player/mpv";

    mpv_handle *mpv = mpv_create();
    
    int c1 = mpv_set_option_string(mpv, "config", "yes");
    int c2 = mpv_set_option_string(mpv, "config-dir", configDir.c_str());
    
    std::cout << "config res: " << c1 << ", " << c2 << std::endl;
    mpv_terminate_destroy(mpv);
    return 0;
}
