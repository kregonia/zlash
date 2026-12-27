const c = @import("../ffi/c.zig");

const APP_CSS =
    \\.node-card {
    \\  padding: 6px 10px;
    \\  border-radius: 10px;
    \\  border: 1px solid alpha(currentColor, 0.10);
    \\  background-color: alpha(currentColor, 0.03);
    \\  font-size: 0.88em;
    \\}
    \\.node-card:hover {
    \\  background-color: alpha(currentColor, 0.08);
    \\}
    \\.node-active {
    \\  border-color: @accent_bg_color;
    \\  background-color: alpha(@accent_bg_color, 0.14);
    \\  font-weight: 600;
    \\}
    \\.delay-fast {
    \\  border-left: 3px solid #2ec27e;
    \\}
    \\.delay-mid {
    \\  border-left: 3px solid #e5a50a;
    \\}
    \\.delay-slow {
    \\  border-left: 3px solid #e01b24;
    \\}
    \\.status-on {
    \\  color: #2ec27e;
    \\  font-weight: 600;
    \\}
    \\.status-off {
    \\  color: #e01b24;
    \\  font-weight: 600;
    \\}
    \\.speed-up {
    \\  color: #2ec27e;
    \\  font-weight: 600;
    \\  font-feature-settings: "tnum";
    \\}
    \\.speed-down {
    \\  color: #3584e4;
    \\  font-weight: 600;
    \\  font-feature-settings: "tnum";
    \\}
    \\.sidebar-status-card {
    \\  padding: 10px 12px;
    \\  border-radius: 10px;
    \\  background-color: alpha(currentColor, 0.05);
    \\}
    \\.log-view {
    \\  font-size: 0.84em;
    \\}
    \\
;

pub fn loadCss() void {
    c.zl_load_css(APP_CSS);
}
