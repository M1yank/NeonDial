// Report only whether the HUD's edit chord is physically held.
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <wayland-client.h>
#include "keystate-client-protocol.h"

struct reader {
    struct org_kde_kwin_keystate *keystate;
    uint32_t name;
    bool pressed[8];
};

static void key_changed(void *data, struct org_kde_kwin_keystate *keystate,
                        uint32_t key, uint32_t state)
{
    (void)keystate;
    struct reader *reader = data;
    if (key >= ORG_KDE_KWIN_KEYSTATE_KEY_ALT && key <= ORG_KDE_KWIN_KEYSTATE_KEY_ALTGR)
        reader->pressed[key] = state == ORG_KDE_KWIN_KEYSTATE_STATE_PRESSED;
}

static const struct org_kde_kwin_keystate_listener keystate_listener = {
    .stateChanged = key_changed,
};

static void global(void *data, struct wl_registry *registry, uint32_t name,
                   const char *interface, uint32_t version)
{
    struct reader *reader = data;
    if (version < 5 || reader->keystate || strcmp(interface, org_kde_kwin_keystate_interface.name))
        return;
    reader->name = name;
    reader->keystate = wl_registry_bind(registry, name, &org_kde_kwin_keystate_interface, 5);
    org_kde_kwin_keystate_add_listener(reader->keystate, &keystate_listener, reader);
    org_kde_kwin_keystate_fetchStates(reader->keystate);
}

static void global_remove(void *data, struct wl_registry *registry, uint32_t name)
{
    (void)registry;
    struct reader *reader = data;
    if (reader->keystate && name == reader->name) {
        org_kde_kwin_keystate_destroy(reader->keystate);
        reader->keystate = NULL;
        memset(reader->pressed, 0, sizeof(reader->pressed));
    }
}

static const struct wl_registry_listener registry_listener = {global, global_remove};

int main(void)
{
    struct wl_display *display = wl_display_connect(NULL);
    if (!display)
        return 1;
    struct reader reader = {0};
    struct wl_registry *registry = wl_display_get_registry(display);
    wl_registry_add_listener(registry, &registry_listener, &reader);
    if (wl_display_roundtrip(display) < 0 || !reader.keystate || wl_display_roundtrip(display) < 0) {
        wl_registry_destroy(registry);
        wl_display_disconnect(display);
        return 2;
    }

    int last = -1;
    do {
        const bool *k = reader.pressed;
        int held = k[ORG_KDE_KWIN_KEYSTATE_KEY_ALT] && k[ORG_KDE_KWIN_KEYSTATE_KEY_CONTROL] &&
                   k[ORG_KDE_KWIN_KEYSTATE_KEY_SHIFT] && !k[ORG_KDE_KWIN_KEYSTATE_KEY_META] &&
                   !k[ORG_KDE_KWIN_KEYSTATE_KEY_ALTGR];
        if (held != last) {
            if (puts(held ? "1" : "0") == EOF || fflush(stdout) == EOF)
                break;
            last = held;
        }
    } while (reader.keystate && wl_display_dispatch(display) >= 0);

    if (reader.keystate)
        org_kde_kwin_keystate_destroy(reader.keystate);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
}
