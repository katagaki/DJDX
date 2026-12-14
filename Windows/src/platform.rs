use image::RgbaImage;

#[cfg(windows)]
pub fn capture_client(x: i32, y: i32, width: i32, height: i32) -> Option<RgbaImage> {
    use windows_sys::Win32::Foundation::{POINT, RECT};
    use windows_sys::Win32::Graphics::Gdi::*;
    use windows_sys::Win32::Storage::Xps::PrintWindow;
    use windows_sys::Win32::UI::WindowsAndMessaging::{GetClientRect, GetForegroundWindow};

    if width <= 0 || height <= 0 {
        return None;
    }
    unsafe {
        let hwnd = GetForegroundWindow();
        if hwnd.is_null() {
            return None;
        }
        let mut client: RECT = std::mem::zeroed();
        if GetClientRect(hwnd, &mut client) == 0 {
            return None;
        }
        let (client_width, client_height) = (client.right - client.left, client.bottom - client.top);
        if x < 0 || y < 0 || x + width > client_width || y + height > client_height {
            return None;
        }
        let window_dc = GetDC(hwnd);
        let memory_dc = CreateCompatibleDC(window_dc);
        let bitmap = CreateCompatibleBitmap(window_dc, client_width, client_height);
        let previous = SelectObject(memory_dc, bitmap as HGDIOBJ);
        let mut info: BITMAPINFO = std::mem::zeroed();
        info.bmiHeader.biSize = std::mem::size_of::<BITMAPINFOHEADER>() as u32;
        info.bmiHeader.biWidth = client_width;
        info.bmiHeader.biHeight = -client_height;
        info.bmiHeader.biPlanes = 1;
        info.bmiHeader.biBitCount = 32;
        let mut pixels = vec![0u8; (client_width * client_height * 4) as usize];
        let mut read = |printed: bool| {
            printed
                && GetDIBits(memory_dc, bitmap, 0, client_height as u32, pixels.as_mut_ptr().cast(), &mut info, DIB_RGB_COLORS) != 0
                && pixels.chunks_exact(4).any(|pixel| pixel[0] != 0 || pixel[1] != 0 || pixel[2] != 0)
        };
        let mut captured = read(PrintWindow(hwnd, memory_dc, 3) != 0);
        if !captured {
            let mut origin = POINT { x: 0, y: 0 };
            ClientToScreen(hwnd, &mut origin);
            let screen_dc = GetDC(std::ptr::null_mut());
            let copied = BitBlt(memory_dc, 0, 0, client_width, client_height, screen_dc, origin.x, origin.y, SRCCOPY) != 0;
            ReleaseDC(std::ptr::null_mut(), screen_dc);
            captured = read(copied);
        }
        SelectObject(memory_dc, previous);
        DeleteObject(bitmap as HGDIOBJ);
        DeleteDC(memory_dc);
        ReleaseDC(hwnd, window_dc);
        if !captured {
            return None;
        }
        let mut image = RgbaImage::new(width as u32, height as u32);
        for row in 0..height {
            for column in 0..width {
                let offset = (((y + row) * client_width + x + column) * 4) as usize;
                image.put_pixel(
                    column as u32,
                    row as u32,
                    image::Rgba([pixels[offset + 2], pixels[offset + 1], pixels[offset], 255]),
                );
            }
        }
        Some(image)
    }
}

#[cfg(not(windows))]
pub fn capture_client(_: i32, _: i32, _: i32, _: i32) -> Option<RgbaImage> {
    None
}

pub fn encode_png(image: &RgbaImage) -> Option<Vec<u8>> {
    let mut bytes = Vec::new();
    image.write_to(&mut std::io::Cursor::new(&mut bytes), image::ImageFormat::Png).ok()?;
    Some(bytes)
}

pub fn plain_webview(builder: wry::WebViewBuilder<'_>) -> wry::WebViewBuilder<'_> {
    let builder = builder.with_devtools(false);
    #[cfg(windows)]
    let builder = {
        use wry::WebViewBuilderExtWindows;
        builder.with_default_context_menus(false)
    };
    builder
}
