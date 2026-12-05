// Sandali background ticker.
//
// Browsers throttle setTimeout/setInterval on the main thread of background
// tabs (to once per minute or less). Dedicated workers are throttled far less,
// so this worker posts a tick every second. Each tick makes the app re-check
// every timer and alarm against its stored absolute end time. The worker
// never counts time itself; it only says "wake up and look at the clock".
let last = Date.now();
setInterval(() => {
  const now = Date.now();
  postMessage({ type: 'tick', now, drift: now - last - 1000 });
  last = now;
}, 1000);
