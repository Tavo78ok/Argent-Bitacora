#!/bin/bash
set -e

APP_NAME="argent-bitacora"
VERSION="1.2.2"
PKG_DIR="${APP_NAME}-pkg"
DEB_FILE="${APP_NAME}_${VERSION}_all.deb"

echo "🧹 Limpiando compilaciones anteriores..."
rm -rf "$PKG_DIR" "$DEB_FILE"

echo "📁 Creando estructura de directorios..."
mkdir -p "$PKG_DIR/DEBIAN"
mkdir -p "$PKG_DIR/usr/bin"
mkdir -p "$PKG_DIR/usr/share/applications"
mkdir -p "$PKG_DIR/usr/share/icons/hicolor/scalable/apps"
mkdir -p "$PKG_DIR/usr/share/argent-bitacora"

echo "📝 Generando archivo DEBIAN/control..."
cat > "$PKG_DIR/DEBIAN/control" << EOF
Package: argent-bitacora
Version: $VERSION
Section: utils
Priority: optional
Architecture: all
Depends: python3, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1, systemd, polkitd, pkexec
Maintainer: OpenArgentOS <soporte@openargentos.com>
Description: Control de logs del sistema para OpenArgentOS
 Una interfaz gráfica ligera basada en GTK4 y Libadwaita para visualizar,
 buscar y limpiar los registros de systemd (journalctl).
EOF

echo "🚀 Generando lanzador en /usr/bin..."
cat > "$PKG_DIR/usr/bin/argent-bitacora" << 'EOF'
#!/bin/bash
exec python3 /usr/share/argent-bitacora/argent-bitacora.py "$@"
EOF
chmod 755 "$PKG_DIR/usr/bin/argent-bitacora"

echo "🖥️ Generando archivo .desktop..."
cat > "$PKG_DIR/usr/share/applications/io.openargentos.Bitacora.desktop" << 'EOF'
[Desktop Entry]
Name=Argent Bitácora
Comment=Control de logs del sistema
Exec=argent-bitacora
Icon=io.openargentos.Bitacora
Terminal=false
Type=Application
Categories=System;Utility;Settings;
Keywords=logs;journal;bitacora;argent;
StartupNotify=true
StartupWMClass=io.openargentos.Bitacora
EOF
chmod 644 "$PKG_DIR/usr/share/applications/io.openargentos.Bitacora.desktop"

echo "🎨 Generando icono SVG..."
cat > "$PKG_DIR/usr/share/icons/hicolor/scalable/apps/io.openargentos.Bitacora.svg" << 'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="128" height="128">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#3584e4"/>
      <stop offset="100%" stop-color="#1c71d8"/>
    </linearGradient>
    <linearGradient id="paper" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#ffffff"/>
      <stop offset="100%" stop-color="#f6f5f4"/>
    </linearGradient>
  </defs>
  <rect x="4" y="4" width="120" height="120" rx="24" ry="24" fill="url(#bg)"/>
  <path d="M 34 24 L 84 24 L 104 44 L 104 104 Q 104 108 100 108 L 34 108 Q 30 108 30 104 L 30 28 Q 30 24 34 24 Z" fill="url(#paper)" stroke="#1a5fb4" stroke-width="2"/>
  <path d="M 84 24 L 84 44 L 104 44 Z" fill="#deddda" stroke="#1a5fb4" stroke-width="2" stroke-linejoin="round"/>
  <line x1="42" y1="50" x2="80" y2="50" stroke="#99c1f1" stroke-width="4" stroke-linecap="round"/>
  <line x1="42" y1="62" x2="92" y2="62" stroke="#99c1f1" stroke-width="4" stroke-linecap="round"/>
  <line x1="42" y1="74" x2="70" y2="74" stroke="#99c1f1" stroke-width="4" stroke-linecap="round"/>
  <line x1="42" y1="86" x2="85" y2="86" stroke="#99c1f1" stroke-width="4" stroke-linecap="round"/>
  <circle cx="86" cy="82" r="18" fill="none" stroke="#26a269" stroke-width="6"/>
  <line x1="98" y1="94" x2="112" y2="108" stroke="#26a269" stroke-width="8" stroke-linecap="round"/>
</svg>
EOF
chmod 644 "$PKG_DIR/usr/share/icons/hicolor/scalable/apps/io.openargentos.Bitacora.svg"

echo "🐍 Escribiendo el código de la aplicación (v$VERSION)..."
cat > "$PKG_DIR/usr/share/argent-bitacora/argent-bitacora.py" << 'PYEOF'
#!/usr/bin/env python3
import subprocess
import threading
import os
import pwd
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
gi.require_version("Pango", "1.0")
from gi.repository import Gtk, Adw, GLib, Gio, Pango

# --- LÍNEA MÁGICA PARA EL ICONO ---
GLib.set_prgname("io.openargentos.Bitacora")
GLib.set_application_name("Argent Bitácora")

class LogViewerWindow(Adw.Window):
    def __init__(self, parent, run_command_cb):
        super().__init__(transient_for=parent, modal=False)
        self.set_title("Registros del sistema")
        self.set_default_size(950, 650)
        self.run_command_cb = run_command_cb
        
        self.filters = [
            ("Todos los logs", []),
            ("Solo errores críticos", ["-p", "3"]),
            ("Solo Kernel", ["-k"]),
            ("Solo este arranque", ["-b"])
        ]
        self.current_filter_args = []
        
        header = Adw.HeaderBar()
        header.set_title_widget(Adw.WindowTitle(title="Registros del sistema", subtitle="Últimos 1000 eventos"))
        
        refresh_btn = Gtk.Button.new_from_icon_name("view-refresh-symbolic")
        refresh_btn.set_tooltip_text("Actualizar registros")
        refresh_btn.connect("clicked", self.on_refresh_clicked)
        header.pack_start(refresh_btn)
        
        filter_model = Gtk.StringList.new([f[0] for f in self.filters])
        self.filter_dropdown = Gtk.DropDown(model=filter_model)
        self.filter_dropdown.set_tooltip_text("Filtrar registros")
        self.filter_dropdown.connect("notify::selected", self.on_filter_changed)
        header.pack_start(self.filter_dropdown)
        
        export_btn = Gtk.Button.new_from_icon_name("document-save-symbolic")
        export_btn.set_tooltip_text("Exportar a archivo de texto")
        export_btn.connect("clicked", self.on_export_clicked)
        header.pack_end(export_btn)
        
        search_btn = Gtk.ToggleButton()
        search_btn.set_icon_name("system-search-symbolic")
        search_btn.set_tooltip_text("Buscar en los registros")
        search_btn.connect("toggled", self.on_search_toggled)
        header.pack_end(search_btn)
        
        self.search_bar = Gtk.SearchBar()
        self.search_entry = Gtk.SearchEntry()
        self.search_entry.set_placeholder_text("Buscar en los logs...")
        self.search_entry.connect("search-changed", self.on_search_changed)
        self.search_bar.set_child(self.search_entry)
        self.search_bar.connect_entry(self.search_entry)
        
        self.text_view = Gtk.TextView()
        self.text_view.set_editable(False)
        self.text_view.set_cursor_visible(False)
        self.text_view.set_monospace(True)
        self.text_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        self.text_view.set_left_margin(12)
        self.text_view.set_right_margin(12)
        self.text_view.set_top_margin(12)
        self.text_view.set_bottom_margin(12)
        
        scrolled = Gtk.ScrolledWindow()
        scrolled.set_child(self.text_view)
        scrolled.set_vexpand(True)
        
        self.spinner = Gtk.Spinner()
        self.spinner.set_halign(Gtk.Align.CENTER)
        self.spinner.set_valign(Gtk.Align.CENTER)
        self.spinner.set_size_request(48, 48)
        
        self.overlay = Gtk.Overlay()
        self.overlay.set_child(scrolled)
        self.overlay.add_overlay(self.spinner)
        
        toolbar_view = Adw.ToolbarView()
        toolbar_view.add_top_bar(header)
        toolbar_view.add_top_bar(self.search_bar)
        toolbar_view.set_content(self.overlay)
        
        self.toast_overlay = Adw.ToastOverlay()
        self.toast_overlay.set_child(toolbar_view)
        self.set_content(self.toast_overlay)
        
        self.load_logs()
        
    def on_filter_changed(self, dropdown, _pspec):
        idx = dropdown.get_selected()
        self.current_filter_args = self.filters[idx][1]
        self.load_logs()
        
    def on_refresh_clicked(self, _btn):
        self.load_logs()
        
    def on_search_toggled(self, btn):
        active = btn.get_active()
        self.search_bar.set_search_mode(active)
        if active:
            self.search_entry.grab_focus()
        else:
            self.search_entry.set_text("")
            
    def on_search_changed(self, entry):
        search_text = entry.get_text()
        buf = self.text_view.get_buffer()
        
        start_iter = buf.get_start_iter()
        end_iter = buf.get_end_iter()
        buf.remove_tag_by_name("search-match", start_iter, end_iter)
        
        if not search_text:
            return
            
        if not buf.get_tag_table().lookup("search-match"):
            tag = Gtk.TextTag.new("search-match")
            tag.set_property("background", "#f9e2af") 
            tag.set_property("foreground", "#11111b") 
            buf.get_tag_table().add(tag)
            
        start_iter = buf.get_start_iter()
        while True:
            match = start_iter.forward_search(search_text, Gtk.TextSearchFlags.CASE_INSENSITIVE, None)
            if not match:
                break
            match_start, match_end = match
            buf.apply_tag_by_name("search-match", match_start, match_end)
            start_iter = match_end
        
    def load_logs(self):
        self.spinner.start()
        self.spinner.set_visible(True)
        self.text_view.get_buffer().set_text("Cargando registros...")
        
        def worker():
            cmd = ["journalctl", "-n", "1000", "--no-pager", "-q"] + self.current_filter_args
            ok, out, err = self.run_command_cb(cmd)
            GLib.idle_add(self.apply_logs, ok, out, err)
            
        threading.Thread(target=worker, daemon=True).start()
        
    def apply_logs(self, ok, out, err):
        self.spinner.stop()
        self.spinner.set_visible(False)
        
        buf = self.text_view.get_buffer()
        if ok:
            buf.set_text(out)
            end_iter = buf.get_end_iter()
            self.text_view.scroll_to_iter(end_iter, 0.0, False, 0.0, 1.0)
        else:
            buf.set_text(f"Error al leer los logs:\n{err}")
        return False

    def on_export_clicked(self, _btn):
        dialog = Gtk.FileDialog()
        dialog.set_title("Guardar Registros")
        dialog.set_initial_name("argent-bitacora-logs.txt")
        
        file_filter = Gtk.FileFilter()
        file_filter.set_name("Archivos de texto (*.txt)")
        file_filter.add_pattern("*.txt")
        
        filters = Gio.ListStore.new(Gtk.FileFilter)
        filters.append(file_filter)
        dialog.set_filters(filters)
        dialog.set_default_filter(file_filter)
        
        dialog.save(self, None, self.on_export_finish)
        
    def on_export_finish(self, dialog, result):
        try:
            file = dialog.save_finish(result)
            if file:
                path = file.get_path()
                buf = self.text_view.get_buffer()
                text = buf.get_text(buf.get_start_iter(), buf.get_end_iter(), True)
                
                with open(path, "w", encoding="utf-8") as f:
                    f.write(text)
                
                toast = Adw.Toast(title="✅ Registros exportados exitosamente")
                self.toast_overlay.add_toast(toast)
        except GLib.Error:
            pass

class BitacoraApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="io.openargentos.Bitacora", flags=Gio.ApplicationFlags.FLAGS_NONE)
        self.connect("activate", self.on_activate)
        self.log_win = None
        self.retention_options = [
            ("Borrar todo (1 segundo)", "1s"),
            ("Conservar 1 día", "1d"),
            ("Conservar 3 días", "3d"),
            ("Conservar 1 semana", "1w"),
            ("Conservar 1 mes", "1M")
        ]

    def on_activate(self, app):
        self.win = Adw.ApplicationWindow(application=app)
        self.win.set_title("Argent Bitácora")
        self.win.set_default_size(560, 620)

        header = Adw.HeaderBar()
        header.set_title_widget(Adw.WindowTitle(title="Argent Bitácora", subtitle="Control de logs del sistema"))

        refresh_btn = Gtk.Button.new_from_icon_name("view-refresh-symbolic")
        refresh_btn.set_tooltip_text("Actualizar estado")
        refresh_btn.connect("clicked", lambda *_: self.update_status_async())
        header.pack_start(refresh_btn)

        toolbar_view = Adw.ToolbarView()
        toolbar_view.add_top_bar(header)

        main_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        for side in ("top", "bottom", "start", "end"):
            getattr(main_box, f"set_margin_{side}")(24)

        status_group = Adw.PreferencesGroup(title="Estado del Journal")
        self.usage_row = Adw.ActionRow(title="Espacio ocupado", subtitle="Calculando...")
        self.time_row = Adw.ActionRow(title="Rango de logs", subtitle="Calculando...")
        status_group.add(self.usage_row)
        status_group.add(self.time_row)
        
        self.fix_perm_row = Adw.ActionRow(
            title="Permisos insuficientes",
            subtitle="Necesitás acceso a los logs del sistema"
        )
        self.fix_perm_button = Gtk.Button(label="Otorgar permisos")
        self.fix_perm_button.add_css_class("suggested-action")
        self.fix_perm_button.set_valign(Gtk.Align.CENTER)
        self.fix_perm_button.connect("clicked", self.on_fix_permissions_clicked)
        
        self.fix_perm_row.add_suffix(self.fix_perm_button)
        self.fix_perm_row.set_visible(False) 
        
        status_group.add(self.fix_perm_row)
        main_box.append(status_group)

        view_group = Adw.PreferencesGroup(title="Visualización")
        self.view_row = Adw.ActionRow(title="Ver registros del sistema", subtitle="Últimos 1000 eventos")
        self.view_button = Gtk.Button(label="Abrir")
        self.view_button.set_valign(Gtk.Align.CENTER)
        self.view_button.connect("clicked", self.on_view_clicked)
        self.view_row.add_suffix(self.view_button)
        view_group.add(self.view_row)
        main_box.append(view_group)

        clean_group = Adw.PreferencesGroup(title="Limpieza")
        self.retention_row = Adw.ComboRow(title="Tiempo a conservar", subtitle="Los logs más antiguos serán eliminados")
        model = Gtk.StringList.new([opt[0] for opt in self.retention_options])
        self.retention_row.set_model(model)
        self.retention_row.set_selected(2)
        clean_group.add(self.retention_row)
        
        self.clean_row = Adw.ActionRow(title="Ejecutar limpieza", subtitle="Requiere permisos de administrador")
        self.clean_button = Gtk.Button(label="Limpiar ahora")
        self.clean_button.add_css_class("destructive-action")
        self.clean_button.set_valign(Gtk.Align.CENTER)
        self.clean_button.connect("clicked", self.on_clean_clicked)
        self.clean_row.add_suffix(self.clean_button)
        clean_group.add(self.clean_row)
        main_box.append(clean_group)

        self.status_label = Gtk.Label(label="")
        self.status_label.add_css_class("dim-label")
        self.status_label.set_wrap(True)
        self.status_label.set_justify(Gtk.Justification.CENTER)
        main_box.append(self.status_label)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_child(main_box)
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        toolbar_view.set_content(scrolled)
        self.win.set_content(toolbar_view)
        self.win.present()

        GLib.idle_add(self.update_status_async)

    def run_command(self, cmd, as_root=False, timeout=120):
        try:
            full_cmd = (["pkexec"] + cmd) if as_root else cmd
            r = subprocess.run(full_cmd, capture_output=True, text=True, timeout=timeout)
            return r.returncode == 0, r.stdout.strip(), r.stderr.strip()
        except subprocess.TimeoutExpired:
            return False, "", "Tiempo de espera agotado"
        except FileNotFoundError as e:
            return False, "", f"Comando no encontrado: {e}"
        except Exception as e:
            return False, "", str(e)

    def _set_status(self, txt):
        self.status_label.set_label(txt)
        return False

    @staticmethod
    def _is_permission_error(err: str) -> bool:
        low = err.lower()
        return ("insufficient permissions" in low or "not seeing messages" in low or "no journal files were opened" in low)

    def update_status_async(self):
        self.usage_row.set_subtitle("Calculando...")
        self.time_row.set_subtitle("Calculando...")
        threading.Thread(target=self._status_worker, daemon=True).start()
        return False

    def _status_worker(self):
        ok, out, err = self.run_command(["journalctl", "--disk-usage"])
        has_perm_error = False
        
        if ok and out:
            usage = out.splitlines()[0]
        elif self._is_permission_error(err):
            usage = "Sin permisos de lectura"
            has_perm_error = True
        else:
            usage = (err.splitlines() or ["No se pudo obtener"])[0]

        ok2, out2, err2 = self.run_command(["journalctl", "--list-boots"])
        if ok2 and out2:
            n = sum(1 for line in out2.splitlines() if line.strip())
            boots = f"{n} arranques registrados" if n > 1 else ("1 arranque registrado" if n == 1 else "Sin datos")
        elif self._is_permission_error(err2):
            boots = "Sin permisos"
            has_perm_error = True
        else:
            boots = "No disponible"

        GLib.idle_add(self._apply_status, usage, boots, has_perm_error)

    def _apply_status(self, usage, boots, has_perm_error):
        self.usage_row.set_subtitle(usage)
        self.time_row.set_subtitle(boots)
        self.fix_perm_row.set_visible(has_perm_error)
        return False

    def on_fix_permissions_clicked(self, _btn):
        self.fix_perm_button.set_sensitive(False)
        self._set_status("Otorgando permisos... (puede pedir contraseña)")
        
        def worker():
            user = pwd.getpwuid(os.getuid()).pw_name
            # FIX: Usamos la ruta absoluta /usr/sbin/usermod
            cmd = ["pkexec", "/usr/sbin/usermod", "-aG", "adm,systemd-journal", user]
            try:
                res = subprocess.run(cmd, capture_output=True, text=True)
                if res.returncode == 0:
                    GLib.idle_add(self._after_fix_permissions, True, "")
                else:
                    GLib.idle_add(self._after_fix_permissions, False, res.stderr)
            except Exception as e:
                GLib.idle_add(self._after_fix_permissions, False, str(e))
                
        threading.Thread(target=worker, daemon=True).start()

    def _after_fix_permissions(self, ok, err):
        self.fix_perm_button.set_sensitive(True)
        if ok:
            self._set_status("✅ Permisos otorgados.\nPor favor, cerrá sesión y volvé a entrar para que se apliquen.")
        else:
            last = (err.splitlines() or ["Error desconocido"])[-1]
            self._set_status(f"⚠ Error: {last}")
        return False

    def on_view_clicked(self, _btn):
        if not self.log_win:
            self.log_win = LogViewerWindow(self.win, self.run_command)
            self.log_win.connect("close-request", self.on_log_win_close)
        self.log_win.present()

    def on_log_win_close(self, _win):
        self.log_win = None
        return False

    def on_clean_clicked(self, _btn):
        selected_index = self.retention_row.get_selected()
        time_str = self.retention_options[selected_index][1]
        
        dialog = Adw.AlertDialog(
            heading="¿Limpiar logs?",
            body=f"Se eliminarán los logs más antiguos a {self.retention_options[selected_index][0].lower()}.\nEsta acción no se puede deshacer.",
        )
        dialog.add_response("cancel", "Cancelar")
        dialog.add_response("clean", "Limpiar")
        dialog.set_response_appearance("clean", Adw.ResponseAppearance.DESTRUCTIVE)
        dialog.set_default_response("cancel")
        dialog.set_close_response("cancel")
        dialog.connect("response", self.on_clean_confirm, time_str)
        dialog.present(self.win)

    def on_clean_confirm(self, _dialog, response, time_str):
        if response != "clean":
            return
        self.clean_button.set_sensitive(False)
        self._set_status("Limpiando... (puede pedir contraseña)")
        threading.Thread(target=self._clean_worker, args=(time_str,), daemon=True).start()

    def _clean_worker(self, time_str):
        ok, out, err = self.run_command(["journalctl", f"--vacuum-time={time_str}"], as_root=True)
        GLib.idle_add(self._after_clean, ok, out, err)

    def _after_clean(self, ok, out, err):
        self.clean_button.set_sensitive(True)
        low_err = err.lower()

        if ok:
            if "freed 0b" in out.lower() or "freed 0" in out.lower():
                self._set_status("✓ 0 B liberados.\nNo hay logs más antiguos que el período seleccionado.")
            else:
                freed = next((line for line in out.splitlines() if "freed" in line.lower()), "Logs eliminados")
                self._set_status(f"✓ Limpieza completada.\n{freed}")
            
            self.update_status_async()
            if self.log_win:
                self.log_win.load_logs()
            return False

        if "authentication agent" in low_err or "not authorized" in low_err:
            self._set_status("⚠ No hay agente polkit disponible.\nEjecutá en terminal: sudo journalctl --vacuum-time=" + time_str)
        else:
            last = (err.splitlines() or ["Error desconocido"])[-1]
            self._set_status(f"⚠ Error: {last}")
        return False

def main():
    BitacoraApp().run(None)

if __name__ == "__main__":
    main()
PYEOF
chmod 644 "$PKG_DIR/usr/share/argent-bitacora/argent-bitacora.py"

echo "⚙️ Generando script postinst (permisos automáticos)..."
cat > "$PKG_DIR/DEBIAN/postinst" << 'EOF'
#!/bin/bash
set -e
if [ "$1" = "configure" ]; then
    if [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != "root" ]; then
        usermod -aG adm,systemd-journal "$SUDO_USER" || true
    fi
fi
EOF
chmod 755 "$PKG_DIR/DEBIAN/postinst"

echo "📦 Ajustando permisos finales..."
chmod 755 "$PKG_DIR/DEBIAN"

echo "🔨 Construyendo el paquete .deb..."
dpkg-deb --build --root-owner-group "$PKG_DIR" "$DEB_FILE"

echo ""
echo "✅ ¡Compilación exitosa! (Versión $VERSION)"
echo "El paquete se encuentra en: $(pwd)/$DEB_FILE"
echo ""
echo "Para actualizar tu sistema, ejecutá:"
echo "  sudo apt install --reinstall ./$DEB_FILE"