use windows::Win32::System::LibraryLoader::GetModuleHandleW;
use windows::Win32::UI::HiDpi::{GetDpiForSystem, GetSystemMetricsForDpi};
use windows::Win32::UI::WindowsAndMessaging::{
    HICON, IMAGE_ICON, LR_DEFAULTCOLOR, LoadImageW, SM_CXSMICON, SM_CYSMICON,
};
use windows::core::PCWSTR;

/// Resource ID `1` embedded at compile time from `assets/virevent.ico` (see `build.rs`).
const APP_ICON_RESOURCE_ID: usize = 1;

/// Returns the target pixel dimensions `(width, height)` for the Windows System Tray icon
/// at the current system/primary display DPI (`16x16` @ 100%, `20x20` @ 125%, `24x24` @ 150%, `32x32` @ 200%).
pub fn current_tray_icon_metrics() -> (i32, i32) {
    // SAFETY: `GetDpiForSystem` and `GetSystemMetricsForDpi` are standard side-effect-free Win32 queries.
    unsafe {
        let dpi = GetDpiForSystem();
        let cx = GetSystemMetricsForDpi(SM_CXSMICON, dpi).max(16);
        let cy = GetSystemMetricsForDpi(SM_CYSMICON, dpi).max(16);
        (cx, cy)
    }
}

/// Loads the embedded multi-resolution `assets/virevent.ico` resource from `virevent-tray.exe`
/// at the exact `(cx, cy)` pixel resolution requested by the Windows System Tray.
///
/// The returned `HICON` is owned by the caller and must be freed via `DestroyIcon`.
pub fn load_tray_icon_for_size(cx: i32, cy: i32) -> Option<HICON> {
    // SAFETY: Loading icon resource ID `1` from the current executable's `HMODULE`.
    unsafe {
        let hmodule = GetModuleHandleW(None).ok()?;
        let handle = LoadImageW(
            Some(hmodule.into()),
            PCWSTR(APP_ICON_RESOURCE_ID as *const u16),
            IMAGE_ICON,
            cx,
            cy,
            LR_DEFAULTCOLOR,
        )
        .ok()?;
        if handle.is_invalid() {
            return None;
        }
        Some(HICON(handle.0))
    }
}
