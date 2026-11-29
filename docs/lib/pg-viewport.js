// Realigns the app (a body in position:fixed) on the VISUAL VIEWPORT.
//
// On mobile — iOS above all — opening the keyboard shrinks the visual viewport (the area
// actually visible) but NOT the layout viewport. An app anchored in position:fixed to the
// layout viewport therefore stays aligned with the top of the PAGE rather than the top of what
// is VISIBLE: as soon as the browser slides the visual viewport (on focus, or when scrolling
// with the keyboard up), the toolbar drifts upwards and then disappears.
//
// No static CSS property fixes this. The only reliable answer is to listen to visualViewport
// (resize and scroll) and actively reposition the app so that it covers exactly what is
// visible — height = vv.height, offset = vv.offsetTop. The bar then stays against the top edge
// of the visible area, keyboard up or not.
//
// Returns a disposer, which removes the listeners and lays the body flat again.
export function pinToVisualViewport() {
    const vv = window.visualViewport;
    if (!vv) {
        return () => {};
    }
    const body = document.body;
    // Whether something that takes the keyboard has the focus: the only time the visible area really differs from the page.
    // An element taken with inputmode="none" (the text sink of lib/pg-text-input.js, armed before a keyboard is asked for) has the
    // focus WITHOUT a keyboard: nothing has shrunk, and the offset iOS reports must not be followed.
    const typing = () => {
        const el = document.activeElement;
        return !!el && el.getAttribute('inputmode') !== 'none'
            && (el.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(el.tagName));
    };
    const sync = () => {
        if (!typing()) {
            // No keyboard: the visible area IS the page, and position:fixed already fills it. The offset iOS reports after a
            // rotation is not to be followed here: it is about the height of the status bar (-53 once, +56 another time,
            // measured on a device) while nothing has scrolled, and following it left a strip above the toolbar and cut the
            // bottom of the page.
            body.style.height = '';
            body.style.transform = '';
            return;
        }
        body.style.height = vv.height + 'px';
        // Never negative: iOS reports an offset of about -53 right after a rotation, the visible area then
        // reaching above the top of the page. Nothing is painted up there, and following it would slide the
        // toolbar into that strip (measured on the device: `vv 375@-53`, toolbar lost).
        body.style.transform = 'translateY(' + Math.max(0, vv.offsetTop) + 'px)';
    };
    // A rotation is the case the two visualViewport events do not cover: iOS may fire neither, or fire them
    // with the sizes of the orientation just left, and the app would keep the old height and offset — the
    // toolbar above the screen and an empty strip below. The window's own events catch the turn, and the
    // sizes are read again as they settle.
    let settle = [];
    const resync = () => {
        sync();
        settle.forEach(clearTimeout);
        settle = [100, 300, 700, 1200].map((ms) => setTimeout(sync, ms));
    };
    const turn = screen.orientation;
    // The focus moves after the event that caused it, so it is read once the event has been handled.
    const refocus = () => setTimeout(sync, 0);
    vv.addEventListener('resize', sync);
    vv.addEventListener('scroll', sync);
    document.addEventListener('focusin', refocus);
    document.addEventListener('focusout', refocus);
    window.addEventListener('resize', resync);
    window.addEventListener('orientationchange', resync);
    if (turn) {
        turn.addEventListener('change', resync);
    }
    sync();
    return () => {
        vv.removeEventListener('resize', sync);
        vv.removeEventListener('scroll', sync);
        document.removeEventListener('focusin', refocus);
        document.removeEventListener('focusout', refocus);
        window.removeEventListener('resize', resync);
        window.removeEventListener('orientationchange', resync);
        if (turn) {
            turn.removeEventListener('change', resync);
        }
        settle.forEach(clearTimeout);
        body.style.height = '';
        body.style.transform = '';
    };
}
