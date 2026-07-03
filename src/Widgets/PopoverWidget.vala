/*
 * Copyright 2011-2020 elementary, Inc. (https://elementary.io)
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public
 * License as published by the Free Software Foundation; either
 * version 2 of the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * General Public License for more details.
 *
 * You should have received a copy of the GNU General Public
 * License along with this program; if not, write to the
 * Free Software Foundation, Inc., 51 Franklin Street - Fifth Floor,
 * Boston, MA 02110-1301, USA.
 */

public class Power.Widgets.PopoverWidget : Gtk.Box {
    [DBus (name = "org.freedesktop.ScreenSaver")]
    private interface LockObject : Object {
        public abstract void lock () throws GLib.Error;
    }

    [DBus (name = "org.gnome.SessionManager")]
    private interface SessionManagerObject : Object {
        public abstract void logout (uint mode) throws GLib.Error;
        public abstract void reboot () throws GLib.Error;
        public abstract void shutdown () throws GLib.Error;
    }

    [DBus (name = "org.freedesktop.login1.Manager")]
    private interface LoginManagerObject : Object {
        public abstract void suspend (bool interactive) throws GLib.Error;
        public abstract string can_suspend () throws GLib.Error;
    }

    [DBus (name = "org.freedesktop.DisplayManager.Seat")]
    private interface DisplayManagerSeatObject : Object {
        public abstract void switch_to_greeter () throws GLib.Error;
    }

    public bool is_in_session { get; construct; default = false; }

    private static Services.DeviceManager dm;

    private Gtk.Revealer device_separator_revealer;

    private PowerModeList power_mode_list;

    public PopoverWidget (bool is_in_session) {
        Object (is_in_session: is_in_session);
    }

    static construct {
        dm = Services.DeviceManager.get_default ();
    }

    construct {
        var settings = new GLib.Settings ("io.elementary.desktop.wingpanel.power");

        var device_list = new DeviceList ();

        var device_list_revealer = new Gtk.Revealer () {
            child = device_list,
        };

        var device_separator = new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_top = 3,
            margin_bottom = 3
        };

        device_separator_revealer = new Gtk.Revealer () {
            child = device_separator,
        };

        var last_separator = new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_top = 3,
            margin_bottom = 3
        };

        var last_separator_revealer = new Gtk.Revealer () {
            reveal_child = dm.brightness != -1,
            child = last_separator,
        };

        var show_percent_switch = new Granite.SwitchModelButton (_("Show Percentage"));
        show_percent_switch.add_css_class (Granite.STYLE_CLASS_H4_LABEL);

        var show_percent_sep = new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_top = 3,
            margin_bottom = 3
        };

        var show_percent_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        show_percent_box.append (show_percent_switch);
        show_percent_box.append (show_percent_sep);

        var show_percent_revealer = new Gtk.Revealer () {
            child = show_percent_box,
        };

        power_mode_list = new PowerModeList ();

        var power_mode_separator = new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_top = 3,
            margin_bottom = 3
        };

        var session_actions_separator = new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_top = 3,
            margin_bottom = 3
        };

        var session_actions = new SessionActions ();

        var show_settings_button = new Wingpanel.PopoverMenuItem () {
            margin_bottom = 3,
            text = _("Power Settings…")
        };

        orientation = VERTICAL;
        append (show_percent_revealer);
        append (device_list_revealer);
        append (device_separator_revealer);

        if (dm.backlight.present) {
            var screen_brightness = new ScreenBrightness ();
            append (screen_brightness);
        }

        if (PowerModeList.successfully_initialized) {
            append (power_mode_separator);
            append (power_mode_list);
        }

        if (is_in_session) {
            append (last_separator_revealer);
            append (session_actions);
            append (session_actions_separator);
            append (show_settings_button);
        }

        update_device_separator_revealer ();

        dm.notify["has-battery"].connect ((s, p) => {
            update_device_separator_revealer ();
        });

        settings.bind ("show-percentage", show_percent_switch, "active", SettingsBindFlags.DEFAULT);

        dm.bind_property (
            "has-battery",
            device_list_revealer,
            "reveal-child",
            GLib.BindingFlags.DEFAULT | GLib.BindingFlags.SYNC_CREATE
        );

        if (dm.has_battery && dm.display_device.is_a_battery) {
            show_percent_revealer.reveal_child = true;
        }

        show_settings_button.clicked.connect (() => {
            try {
                AppInfo.launch_default_for_uri ("settings://power", null);
            } catch (Error e) {
                warning ("Failed to open power settings: %s", e.message);
            }
        });

        dm.brightness_changed.connect ((brightness) => {
            if (brightness != -1) {
                last_separator_revealer.reveal_child = true;
            } else {
                last_separator_revealer.reveal_child = false;
            }
        });
    }

    private void update_device_separator_revealer () {
        device_separator_revealer.reveal_child = dm.backlight.present && dm.has_battery;
    }

    private class SessionActions : Gtk.Grid {
        construct {
            column_homogeneous = true;
            column_spacing = 3;
            margin_start = 6;
            margin_end = 6;
            margin_top = 3;
            margin_bottom = 3;
            row_spacing = 3;

            var lock_button = create_action_button (
                "system-lock-screen-symbolic",
                _("Lock"),
                _("Lock the screen without ending your session")
            );
            lock_button.clicked.connect (lock_screen);

            var switch_user_button = create_action_button (
                "system-switch-user-symbolic",
                _("Switch User"),
                _("Lock the screen and show the user list")
            );
            switch_user_button.clicked.connect (switch_user);

            var sleep_button = create_action_button (
                "system-suspend-symbolic",
                _("Sleep"),
                _("Put the computer to sleep")
            );
            sleep_button.clicked.connect (suspend);

            var log_out_button = create_action_button (
                "system-log-out-symbolic",
                _("Log Out…"),
                _("Ask before closing apps and ending your session")
            );
            log_out_button.clicked.connect (log_out);

            var restart_button = create_action_button (
                "system-restart-symbolic",
                _("Restart…"),
                _("Ask before closing apps and restarting the computer")
            );
            restart_button.clicked.connect (restart);

            var shut_down_button = create_action_button (
                "system-shutdown-symbolic",
                _("Shut Down…"),
                _("Ask before closing apps and turning off the computer")
            );
            shut_down_button.clicked.connect (shut_down);

            attach (lock_button, 0, 0, 1, 1);
            attach (switch_user_button, 1, 0, 1, 1);
            attach (sleep_button, 0, 1, 1, 1);
            attach (log_out_button, 1, 1, 1, 1);
            attach (restart_button, 0, 2, 1, 1);
            attach (shut_down_button, 1, 2, 1, 1);
        }

        private Gtk.Button create_action_button (string icon_name, string label, string tooltip) {
            var image = new Gtk.Image.from_icon_name (icon_name) {
                pixel_size = 16
            };

            var label_widget = new Gtk.Label (label) {
                ellipsize = END,
                max_width_chars = 12
            };

            var box = new Gtk.Box (VERTICAL, 3) {
                margin_top = 3,
                margin_bottom = 3,
                margin_start = 3,
                margin_end = 3
            };
            box.append (image);
            box.append (label_widget);

            var button = new Gtk.Button () {
                child = box,
                hexpand = true,
                tooltip_text = tooltip
            };
            button.get_style_context ().add_class ("flat");

            return button;
        }

        private void lock_screen () {
            try {
                var lock_proxy = Bus.get_proxy_sync<LockObject> (
                    BusType.SESSION,
                    "org.freedesktop.ScreenSaver",
                    "/org/freedesktop/ScreenSaver"
                );

                lock_proxy.lock ();
            } catch (Error e) {
                show_action_error (_("Could Not Lock Screen"), e.message);
            }
        }

        private void switch_user () {
            lock_screen ();

            var seat_path = Environment.get_variable ("XDG_SEAT_PATH");
            if (seat_path == null) {
                show_action_error (_("Could Not Switch Users"), "XDG_SEAT_PATH is unset");
                return;
            }

            try {
                var display_manager_proxy = Bus.get_proxy_sync<DisplayManagerSeatObject> (
                    BusType.SYSTEM,
                    "org.freedesktop.DisplayManager",
                    seat_path
                );

                display_manager_proxy.switch_to_greeter ();
            } catch (Error e) {
                show_action_error (_("Could Not Switch Users"), e.message);
            }
        }

        private void suspend () {
            try {
                var login_proxy = Bus.get_proxy_sync<LoginManagerObject> (
                    BusType.SYSTEM,
                    "org.freedesktop.login1",
                    "/org/freedesktop/login1"
                );

                var can_suspend = login_proxy.can_suspend ();
                if (can_suspend == "yes" || can_suspend == "challenge") {
                    login_proxy.suspend (true);
                } else {
                    show_action_error (_("Sleep Is Not Available"), can_suspend);
                }
            } catch (Error e) {
                show_action_error (_("Could Not Put Computer to Sleep"), e.message);
            }
        }

        private void log_out () {
            try {
                var session_proxy = Bus.get_proxy_sync<SessionManagerObject> (
                    BusType.SESSION,
                    "org.gnome.SessionManager",
                    "/org/gnome/SessionManager"
                );

                session_proxy.logout (0);
            } catch (Error e) {
                show_action_error (_("Could Not Show Log Out Confirmation"), e.message);
            }
        }

        private void restart () {
            try {
                var session_proxy = Bus.get_proxy_sync<SessionManagerObject> (
                    BusType.SESSION,
                    "org.gnome.SessionManager",
                    "/org/gnome/SessionManager"
                );

                session_proxy.reboot ();
            } catch (Error e) {
                show_action_error (_("Could Not Show Restart Confirmation"), e.message);
            }
        }

        private void shut_down () {
            try {
                var session_proxy = Bus.get_proxy_sync<SessionManagerObject> (
                    BusType.SESSION,
                    "org.gnome.SessionManager",
                    "/org/gnome/SessionManager"
                );

                session_proxy.shutdown ();
            } catch (Error e) {
                show_action_error (_("Could Not Show Shut Down Confirmation"), e.message);
            }
        }

        private void show_action_error (string title, string details) {
            warning ("%s: %s", title, details);

            var notification = new Notify.Notification (
                title,
                _("Try again from the power menu. Nothing was changed."),
                "dialog-warning-symbolic"
            );
            notification.add_action (
                "open-power-settings",
                _("Open Power Settings"),
                (notification, action) => {
                    try {
                        AppInfo.launch_default_for_uri ("settings://power", null);
                    } catch (Error e) {
                        warning ("Failed to open power settings from error notification: %s", e.message);
                    }
                }
            );
            notification.set_hint (
                "x-canonical-private-synchronous",
                new Variant.string ("indicator-power-session-action")
            );

            try {
                notification.show ();
            } catch (Error e) {
                warning ("Unable to show power action error notification: %s", e.message);
            }
        }
    }
}
