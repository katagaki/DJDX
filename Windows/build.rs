fn main() {
    #[cfg(windows)]
    {
        let mut resource = winresource::WindowsResource::new();
        resource.set_icon("assets/app/DJDX.ico");
        resource.set("ProductName", "DJDX");
        resource.set("FileDescription", "DJDX");
        resource.compile().expect("failed to compile Windows resources");
    }
}
