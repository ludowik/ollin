// A log of what the page's layout does around a rotation, for a device that cannot be reached from here (a phone):
// the sizes the page sees change in steps while the screen turns, and a picture that jumps for a moment can only be
// explained by those steps. Nothing shows until the title is tapped five times; then the last lines of the log are
// drawn over the page, newest last. Every change of what is measured is a line, and a burst of samples (one per frame
// for a second and a half) follows each event that can change the layout, so that a step lasting a few frames is kept.
//
// Returns a disposer.
export function installLayoutLog(toggleEl) {
    const t0 = performance.now();
    const lines = [];
    let last = '';
    let shown = false;
    let taps = [];

    const pre = document.createElement('pre');
    pre.style.cssText = 'position:fixed;left:0;right:0;top:0;z-index:99;margin:0;padding:6px;pointer-events:none;'
        + 'font:9px/1.25 ui-monospace,Menlo,monospace;color:#9f9;background:rgba(0,0,0,0.72);white-space:pre-wrap;display:none';
    document.body.appendChild(pre);

    // What env(safe-area-inset-top) comes to, in pixels: a custom property reads back unresolved, a padding resolved.
    const probe = document.createElement('div');
    probe.style.cssText = 'position:fixed;visibility:hidden;top:0;left:0;padding-top:env(safe-area-inset-top);'
        + 'padding-bottom:env(safe-area-inset-bottom)';
    document.body.appendChild(probe);

    const n = (x) => Math.round(x * 10) / 10;
    const rect = (id) => {
        const el = document.getElementById(id);
        if (!el) {
            return '-';
        }
        const r = el.getBoundingClientRect();
        return n(r.top) + '+' + n(r.height);
    };
    const snapshot = () => {
        const vv = window.visualViewport;
        const style = getComputedStyle(probe);
        return [
            'ang ' + (screen.orientation ? screen.orientation.angle : '-'),
            'win ' + window.innerWidth + 'x' + window.innerHeight,
            'vv ' + (vv ? Math.round(vv.width) + 'x' + Math.round(vv.height) + '@' + n(vv.offsetTop) : '-'),
            'stage ' + rect('stage'),
            'canvas ' + rect('canvas'),
            'safe ' + style.paddingTop + '/' + style.paddingBottom,
        ].join('  ');
    };
    const render = () => {
        pre.textContent = lines.slice(-26).join('\n');
    };
    const sample = () => {
        const now = snapshot();
        if (now === last) {
            return;
        }
        last = now;
        lines.push(((performance.now() - t0) / 1000).toFixed(2) + ' ' + now);
        if (lines.length > 200) {
            lines.shift();
        }
        if (shown) {
            render();
        }
    };

    let burst = 0;
    const burstSample = () => {
        const mine = ++burst;
        let frames = 0;
        const step = () => {
            if (mine !== burst) {
                return;
            }
            sample();
            if (++frames < 90) {
                requestAnimationFrame(step);
            }
        };
        step();
    };

    // The title stops its taps: the launch screen starts the program on a tap anywhere, and five taps could not be made if the first one did.
    const toggle = (event) => {
        event.stopPropagation();
        const now = performance.now();
        taps = taps.filter((t) => now - t < 3000);
        taps.push(now);
        if (taps.length >= 5) {
            taps = [];
            shown = !shown;
            pre.style.display = shown ? 'block' : 'none';
            sample();
            render();
        }
    };

    const turn = screen.orientation;
    const vv = window.visualViewport;
    window.addEventListener('resize', burstSample);
    window.addEventListener('orientationchange', burstSample);
    if (turn) {
        turn.addEventListener('change', burstSample);
    }
    if (vv) {
        vv.addEventListener('resize', burstSample);
        vv.addEventListener('scroll', burstSample);
    }
    if (toggleEl) {
        toggleEl.addEventListener('click', toggle);
    }
    sample();

    return () => {
        burst++;
        window.removeEventListener('resize', burstSample);
        window.removeEventListener('orientationchange', burstSample);
        if (turn) {
            turn.removeEventListener('change', burstSample);
        }
        if (vv) {
            vv.removeEventListener('resize', burstSample);
            vv.removeEventListener('scroll', burstSample);
        }
        if (toggleEl) {
            toggleEl.removeEventListener('click', toggle);
        }
        pre.remove();
        probe.remove();
    };
}
