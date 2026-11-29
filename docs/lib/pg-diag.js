// A log of what the page's layout does around a rotation, for a device that cannot be reached from here (a phone):
// the sizes the page sees change in steps while the screen turns, and a picture that jumps for a moment can only be
// explained by those steps. Nothing shows until the title is tapped five times; then the last lines of the log are
// drawn over the page, newest last. Every change of what is measured is a line, and a burst of samples (one per frame
// for a second and a half) follows each event that can change the layout, so that a step lasting a few frames is kept.
//
import { safeAreaProbe } from './pg-viewport.js';

// Returns a disposer.
export function installLayoutLog(toggleEl) {
    const t0 = performance.now();
    const lines = [];
    let last = '';
    let taps = [];

    const pre = document.createElement('pre');
    pre.style.cssText = 'position:fixed;left:0;right:0;top:0;z-index:99;margin:0;padding:6px;pointer-events:none;'
        + 'font:9px/1.25 ui-monospace,Menlo,monospace;color:#9f9;background:rgba(0,0,0,0.72);white-space:pre-wrap';
    pre.hidden = true;
    document.body.appendChild(pre);

    const safe = safeAreaProbe();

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
        return [
            'ang ' + (screen.orientation ? screen.orientation.angle : '-'),
            'win ' + window.innerWidth + 'x' + window.innerHeight,
            'vv ' + (vv ? Math.round(vv.width) + 'x' + Math.round(vv.height) + '@' + n(vv.offsetTop) : '-'),
            'stage ' + rect('stage'),
            'canvas ' + rect('canvas'),
            'safe ' + safe.top() + '/' + safe.bottom(),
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
        if (!pre.hidden) {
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
            pre.hidden = !pre.hidden;
            sample();
            render();
        }
    };

    const turn = screen.orientation;
    const vv = window.visualViewport;
    const stop = new AbortController();
    const opts = { signal: stop.signal };
    window.addEventListener('resize', burstSample, opts);
    window.addEventListener('orientationchange', burstSample, opts);
    if (turn) {
        turn.addEventListener('change', burstSample, opts);
    }
    if (vv) {
        vv.addEventListener('resize', burstSample, opts);
        vv.addEventListener('scroll', burstSample, opts);
    }
    if (toggleEl) {
        toggleEl.addEventListener('click', toggle, opts);
    }
    sample();

    return () => {
        burst++;
        stop.abort();
        pre.remove();
        safe.remove();
    };
}
