#include <mpv/client.h>
#include <cstdlib>
#include <iostream>
#include <unistd.h>

int main(int argc, char *argv[]) {
    const char *envVideo = std::getenv("FLEX_PLAYER_SAMPLE_VIDEO");
    const char *videoPath = (argc > 1) ? argv[1] : ((envVideo && *envVideo) ? envVideo : "tests/dummy1.mkv");

    mpv_handle *mpv = mpv_create();
    
    mpv_set_option_string(mpv, "vo", "gpu");
    mpv_set_option_string(mpv, "hwdec", "vaapi");
    mpv_set_option_string(mpv, "msg-level", "all=v");
    
    mpv_initialize(mpv);
    
    const char *cmd[] = {"loadfile", videoPath, NULL};
    mpv_command(mpv, cmd);
    
    sleep(1);
    mpv_terminate_destroy(mpv);
    return 0;
}
