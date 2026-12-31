/*
 * marble-dpms: request DPMS on/off on KWin via org_kde_kwin_dpms_manager.
 *
 * Usage: marble-dpms on|off
 * Uses WAYLAND_DISPLAY from the environment.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <wayland-client.h>
#include "wayland-dpms-client-protocol.h"

static struct org_kde_kwin_dpms_manager *dpms_manager;
static struct wl_output *output;

static void registry_global(void *data, struct wl_registry *registry,
                            uint32_t name, const char *interface,
                            uint32_t version)
{
    (void)data;
    (void)version;
    if (strcmp(interface, org_kde_kwin_dpms_manager_interface.name) == 0) {
        dpms_manager = wl_registry_bind(registry, name,
                                        &org_kde_kwin_dpms_manager_interface, 1);
    } else if (strcmp(interface, wl_output_interface.name) == 0 && !output) {
        output = wl_registry_bind(registry, name, &wl_output_interface, 1);
    }
}

static void registry_global_remove(void *data, struct wl_registry *registry,
                                   uint32_t name)
{
    (void)data;
    (void)registry;
    (void)name;
}

static const struct wl_registry_listener registry_listener = {
    .global = registry_global,
    .global_remove = registry_global_remove,
};

int main(int argc, char **argv)
{
    if (argc != 2 || (strcmp(argv[1], "on") != 0 && strcmp(argv[1], "off") != 0)) {
        fprintf(stderr, "usage: %s on|off\n", argv[0]);
        return 2;
    }

    const int mode_on = strcmp(argv[1], "on") == 0;

    struct wl_display *display = wl_display_connect(NULL);
    if (!display) {
        fprintf(stderr, "marble-dpms: cannot connect to Wayland display (WAYLAND_DISPLAY=%s)\n",
                getenv("WAYLAND_DISPLAY") ? getenv("WAYLAND_DISPLAY") : "(unset)");
        return 1;
    }

    struct wl_registry *registry = wl_display_get_registry(display);
    wl_registry_add_listener(registry, &registry_listener, NULL);
    wl_display_roundtrip(display);

    if (!dpms_manager || !output) {
        fprintf(stderr, "marble-dpms: KWin DPMS manager or output not found\n");
        wl_registry_destroy(registry);
        wl_display_disconnect(display);
        return 1;
    }

    struct org_kde_kwin_dpms *dpms = org_kde_kwin_dpms_manager_get(dpms_manager, output);
    if (!dpms) {
        fprintf(stderr, "marble-dpms: failed to create dpms object\n");
        wl_registry_destroy(registry);
        wl_display_disconnect(display);
        return 1;
    }

    org_kde_kwin_dpms_set(dpms,
        mode_on ? ORG_KDE_KWIN_DPMS_MODE_ON : ORG_KDE_KWIN_DPMS_MODE_OFF);
    wl_display_roundtrip(display);

    org_kde_kwin_dpms_destroy(dpms);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
    return 0;
}
