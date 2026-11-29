/*
 * Stub libaudioroute.so for the prebuilt Android 16 audio HAL stack.
 *
 * The Android 16 libar-pal blob links against libaudioroute.so, but the
 * factory image for this device never ships one: PAL simply fails
 * audio_route_init() and runs without AudioRoute XML path support. Android 17
 * enforces DT_NEEDED resolution at dlopen time, so the missing library now
 * aborts the whole HAL instead of degrading gracefully:
 *
 *   dlopen failed: library "libaudioroute.so" not found:
 *     needed by /vendor/lib64/libar-pal.so in namespace (default).
 *
 * Shipping the real Android 17 libaudioroute is not an option: struct
 * audio_route / mixer_ctl changed layout between releases, so Android 17's
 * code walking structures created by the Android 16 blob (or vice versa) dies
 * in mixer_ctl_get_type(). That is observed as:
 *
 *   #00 libtinyalsa.so      mixer_ctl_get_type
 *   #01 libaudioroute.so    audio_route_update_mixer
 *   #02 libaudioroute_ext.so parse_default_ctl
 *   #04 libar-pal.so        ResourceManager::init_audio()
 *
 * These stubs reproduce the factory behaviour: audio_route_init() reports
 * failure so PAL takes its no-AudioRoute path, and every other entry point is
 * defensive against the resulting NULL handle.
 *
 * prebuilt/vendor/lib64/libaudioroute.so is this file built with the tree's
 * clang for aarch64-linux-android; there is no Soong module for it because the
 * blob only has to satisfy libar-pal's DT_NEEDED. Keep the two in sync.
 */

typedef struct audio_route audio_route_t;

struct audio_route *audio_route_init(unsigned int card, const char *xml_path)
{
    (void)card;
    (void)xml_path;
    return 0;
}

void audio_route_free(struct audio_route *ar)
{
    (void)ar;
}

int audio_route_update_mixer(struct audio_route *ar)
{
    (void)ar;
    return -1;
}

int audio_route_apply_path(struct audio_route *ar, const char *name)
{
    (void)ar;
    (void)name;
    return -1;
}

int audio_route_apply_and_update_path(struct audio_route *ar, const char *name)
{
    (void)ar;
    (void)name;
    return -1;
}

int audio_route_reset_path(struct audio_route *ar, const char *name)
{
    (void)ar;
    (void)name;
    return -1;
}

int audio_route_reset_and_update_path(struct audio_route *ar, const char *name)
{
    (void)ar;
    (void)name;
    return -1;
}
