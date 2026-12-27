#include <mpv/client.h>
#include <cstdlib>
#include <iostream>
#include <string>
#include <unistd.h>

int main(int argc, char *argv[]) {
    const char *homeEnv = std::getenv("HOME");
    if (!homeEnv || !*homeEnv) {
        std::cerr << "HOME is not set" << std::endl;
        return 1;
    }
    const std::string configDir = std::string(homeEnv) + "/.config/flex-player/mpv";
    const std::string scriptPath = configDir + "/scripts/kde-hdr-toggle.lua";
    const char *envVideo = std::getenv("FLEX_PLAYER_SAMPLE_VIDEO");
    const char *videoPath = (argc > 1) ? argv[1] : ((envVideo && *envVideo) ? envVideo : "tests/dummy1.mkv");

    mpv_handle *mpv = mpv_create();
    
    mpv_set_option_string(mpv, "config", "yes");
    mpv_set_option_string(mpv, "config-dir", configDir.c_str());
    mpv_set_option_string(mpv, "script", scriptPath.c_str());
    mpv_set_option_string(mpv, "terminal", "yes");
    mpv_set_option_string(mpv, "msg-level", "all=v");
    
    mpv_initialize(mpv);
    
    const char *cmd[] = {"loadfile", videoPath, NULL};
    mpv_command(mpv, cmd);
    
    sleep(2);
    mpv_terminate_destroy(mpv);
    return 0;
}
