use windows::Win32::Foundation::{
    CloseHandle, ERROR_ALREADY_EXISTS, GetLastError, HANDLE, HWND, LPARAM, WPARAM,
};
use windows::Win32::System::Threading::{
    CreateMutexW, OpenMutexW, OpenProcess, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
    QueryFullProcessImageNameW, SYNCHRONIZATION_ACCESS_RIGHTS,
};
use windows::Win32::UI::WindowsAndMessaging::{
    EnumWindows, FindWindowW, GetWindowTextW, GetWindowThreadProcessId, IsIconic, IsWindowVisible,
    PostMessageW, SW_RESTORE, SW_SHOW, SetForegroundWindow, ShowWindow, WM_APP, WM_CLOSE,
};
use windows::core::{BOOL, PCWSTR, PWSTR, w};

const SYNCHRONIZE_RIGHT: SYNCHRONIZATION_ACCESS_RIGHTS = SYNCHRONIZATION_ACCESS_RIGHTS(0x0010_0000);

/// Window class name used by `virevent-tray.exe`'s hidden message-only window.
pub const TRAY_MESSAGE_WINDOW_CLASS: PCWSTR = w!("VireventTrayMessageWindow");

/// Custom Win32 message instructing `virevent-tray.exe` to reload `config.toml` (presets, hotkeys, language).
pub const WM_VIREVENT_RELOAD_CONFIG: u32 = WM_APP + 1;

/// Custom Win32 message instructing `virevent-tray.exe` to spawn or focus `virevent-gui.exe`.
pub const WM_VIREVENT_OPEN_EDITOR: u32 = WM_APP + 2;

/// Notifies a running `virevent-tray.exe` instance (if any) that `config.toml` has changed.
pub fn notify_tray_reload() {
    // SAFETY: `FindWindowW` and `PostMessageW` are safe Win32 user32 calls.
    unsafe {
        if let Ok(hwnd) = FindWindowW(TRAY_MESSAGE_WINDOW_CLASS, PCWSTR::null())
            && !hwnd.is_invalid()
        {
            let _ = PostMessageW(Some(hwnd), WM_VIREVENT_RELOAD_CONFIG, WPARAM(0), LPARAM(0));
        }
    }
}

/// Asks a running `virevent-tray.exe` instance to open or focus `virevent-gui.exe`.
pub fn notify_tray_open_editor() -> bool {
    // SAFETY: `FindWindowW` and `PostMessageW` are safe Win32 user32 calls.
    unsafe {
        if let Ok(hwnd) = FindWindowW(TRAY_MESSAGE_WINDOW_CLASS, PCWSTR::null())
            && !hwnd.is_invalid()
        {
            return PostMessageW(Some(hwnd), WM_VIREVENT_OPEN_EDITOR, WPARAM(0), LPARAM(0)).is_ok();
        }
    }
    false
}

/// Requests a graceful shutdown (`WM_CLOSE`) of a running `virevent-tray.exe` instance.
pub fn notify_tray_quit() -> bool {
    // SAFETY: `FindWindowW` and `PostMessageW` are safe Win32 user32 calls.
    unsafe {
        if let Ok(hwnd) = FindWindowW(TRAY_MESSAGE_WINDOW_CLASS, PCWSTR::null())
            && !hwnd.is_invalid()
        {
            return PostMessageW(Some(hwnd), WM_CLOSE, WPARAM(0), LPARAM(0)).is_ok();
        }
    }
    false
}

/// Returns `true` if a `virevent-tray.exe` instance currently holds `Local\VireventTray`.
pub fn is_tray_running() -> bool {
    // SAFETY: `OpenMutexW` with static wide string and immediate `CloseHandle`.
    unsafe {
        if let Ok(handle) = OpenMutexW(SYNCHRONIZE_RIGHT, false, w!("Local\\VireventTray"))
            && !handle.is_invalid()
        {
            let _ = CloseHandle(handle);
            return true;
        }
    }
    false
}

/// Returns `true` if a `virevent-gui.exe` instance currently holds `Local\VireventGui`.
pub fn is_gui_running() -> bool {
    // SAFETY: `OpenMutexW` with static wide string and immediate `CloseHandle`.
    unsafe {
        if let Ok(handle) = OpenMutexW(SYNCHRONIZE_RIGHT, false, w!("Local\\VireventGui"))
            && !handle.is_invalid()
        {
            let _ = CloseHandle(handle);
            return true;
        }
    }
    false
}

/// Checks whether the process owning `pid` has executable file name `virevent-gui.exe`.
fn is_virevent_gui_process(pid: u32) -> bool {
    if pid == 0 {
        return false;
    }
    // SAFETY: `OpenProcess` with `PROCESS_QUERY_LIMITED_INFORMATION` and bounded stack UTF-16 buffer.
    unsafe {
        let Ok(proc_handle) = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid) else {
            return false;
        };
        if proc_handle.is_invalid() {
            return false;
        }

        let mut buf = [0u16; 1024];
        let mut len = buf.len() as u32;
        let ok = QueryFullProcessImageNameW(
            proc_handle,
            PROCESS_NAME_WIN32,
            PWSTR(buf.as_mut_ptr()),
            &mut len,
        )
        .is_ok();
        let _ = CloseHandle(proc_handle);

        if !ok || len == 0 {
            return false;
        }

        let full_path = String::from_utf16_lossy(&buf[..len as usize]);
        let file_name = full_path
            .rsplit(['\\', '/'])
            .next()
            .unwrap_or(full_path.as_str());
        file_name.eq_ignore_ascii_case("virevent-gui.exe")
    }
}

/// Locates the top-level `"Virevent"` window strictly owned by `virevent-gui.exe`
/// (avoiding false-positive matches with editors like Zed or File Explorer opened on a `virevent` folder).
pub fn find_virevent_gui_hwnd() -> Option<HWND> {
    if !is_gui_running() {
        return None;
    }

    unsafe extern "system" fn enum_windows_proc(hwnd: HWND, lparam: LPARAM) -> BOOL {
        // SAFETY: `lparam` points to `found: Option<HWND>` on the caller's stack frame during synchronous `EnumWindows`.
        unsafe {
            if !IsWindowVisible(hwnd).as_bool() {
                return BOOL(1);
            }

            let mut title_buf = [0u16; 64];
            let title_len = GetWindowTextW(hwnd, &mut title_buf);
            if title_len <= 0 {
                return BOOL(1);
            }
            let title = String::from_utf16_lossy(&title_buf[..title_len as usize]);
            if title != "Virevent" {
                return BOOL(1);
            }

            let mut pid: u32 = 0;
            GetWindowThreadProcessId(hwnd, Some(&mut pid));
            if !is_virevent_gui_process(pid) {
                return BOOL(1);
            }

            let out_ptr = lparam.0 as *mut Option<HWND>;
            *out_ptr = Some(hwnd);
            BOOL(0)
        }
    }

    let mut found: Option<HWND> = None;
    // SAFETY: Synchronous callback with stack pointer `&mut found`.
    unsafe {
        let _ = EnumWindows(Some(enum_windows_proc), LPARAM((&raw mut found) as isize));
    }
    found
}

/// Brings an already-running `virevent-gui.exe` window to the foreground.
pub fn focus_existing_gui_window() -> bool {
    let Some(hwnd) = find_virevent_gui_hwnd() else {
        return false;
    };
    // SAFETY: `hwnd` was just validated as a live top-level `virevent-gui.exe` window.
    unsafe {
        if IsIconic(hwnd).as_bool() {
            let _ = ShowWindow(hwnd, SW_RESTORE);
        } else {
            let _ = ShowWindow(hwnd, SW_SHOW);
        }
        let _ = SetForegroundWindow(hwnd);
    }
    true
}

/// Requests a graceful close (`WM_CLOSE`) of a running `virevent-gui.exe` window.
pub fn notify_gui_quit() -> bool {
    let Some(hwnd) = find_virevent_gui_hwnd() else {
        return false;
    };
    // SAFETY: `PostMessageW` to verified `virevent-gui.exe` `HWND`.
    unsafe { PostMessageW(Some(hwnd), WM_CLOSE, WPARAM(0), LPARAM(0)).is_ok() }
}

/// RAII guard for a named Win32 single-instance mutex (`Local\VireventTray` or `Local\VireventGui`).
pub struct SingleInstanceGuard {
    handle: HANDLE,
}

impl SingleInstanceGuard {
    /// Attempts to acquire a named mutex. Returns `None` if another instance already holds it.
    pub fn try_acquire(mutex_name: &str) -> Option<Self> {
        let wide: Vec<u16> = mutex_name
            .encode_utf16()
            .chain(std::iter::once(0))
            .collect();
        // SAFETY: `wide` is null-terminated UTF-16.
        unsafe {
            let handle = CreateMutexW(None, false, PCWSTR(wide.as_ptr())).ok()?;
            if GetLastError() == ERROR_ALREADY_EXISTS {
                let _ = CloseHandle(handle);
                return None;
            }
            Some(Self { handle })
        }
    }
}

impl Drop for SingleInstanceGuard {
    fn drop(&mut self) {
        if !self.handle.is_invalid() {
            unsafe {
                let _ = CloseHandle(self.handle);
            }
        }
    }
}
