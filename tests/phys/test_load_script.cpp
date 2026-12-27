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
    const std::string scriptPath = std::string(homeEnv) + "/.config/flex-player/mpv/scripts/kde-hdr-toggle.lua";

    mpv_handle *mpv = mpv_create();
    mpv_initialize(mpv);
    
    const char *cmd[] = {"load-script", scriptPath.c_str(), NULL};
    int res = mpv_command(mpv, cmd);
    std::cout << "load-script res: " << res << std::endl;
    
    mpv_terminate_destroy(mpv);
    return 0;
}
