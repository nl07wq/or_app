{{flutter_js}}
{{flutter_build_config}}

const startupTiming = window.__orAppStartupTiming ??= {};
const markStartup = (event, fields = {}) => {
  if (typeof window.__orAppMarkPreDart === 'function') {
    window.__orAppMarkPreDart(event, fields);
  }
};

_flutter.loader.load({
  config: {
    // The loader starts CanvasKit before onEntrypointLoaded runs, so this
    // setting must live here rather than in initializeEngine().
    canvasKitBaseUrl: 'canvaskit/',
  },
  onEntrypointLoaded: async function(engineInitializer) {
    startupTiming.entrypointLoadedMs = performance.now();
    markStartup('entrypoint_loaded', {
      entrypointLoadedMs: startupTiming.entrypointLoadedMs,
    });

    startupTiming.engineInitializeStartMs = performance.now();
    markStartup('engine_initialize_start', {
      engineInitializeStartMs: startupTiming.engineInitializeStartMs,
    });
    const appRunner = await engineInitializer.initializeEngine();
    startupTiming.engineInitializeCompleteMs = performance.now();
    const engineResources = performance.getEntriesByType('resource')
      .filter((entry) => {
        const path = new URL(entry.name).pathname;
        return /\/(?:canvaskit(?:\.js|\.wasm)|flutter_bootstrap\.js|main\.dart\.js|food_input_bridge\.js|or_app_push_bridge\.js|FontManifest\.json|roboto-v32-35b02ca2\.woff2|KFOmCnqEu92Fr1Me4GZLCzYlKw\.woff2)$/.test(path);
      })
      .slice(-16)
      .map((entry) => {
        let resource = 'unknown';
        try {
          resource = new URL(entry.name).pathname.split('/').pop() || 'unknown';
        } catch (_) {}
        return {
          resource,
          variant: new URL(entry.name).pathname.includes('/canvaskit/chromium/')
            ? 'chromium' : resource.startsWith('canvaskit.') ? 'full' : null,
          source: entry.name.startsWith(location.origin + '/')
            ? 'same_origin'
            : 'cross_origin',
          initiatorType: entry.initiatorType || 'unknown',
          startMs: Math.round(entry.startTime),
          responseEndMs: Math.round(entry.responseEnd),
          durationMs: Math.round(entry.duration),
          fetchWaitMs:
            entry.responseStart > 0
              ? Math.round(entry.responseStart - entry.fetchStart)
              : null,
          downloadMs:
            entry.responseStart > 0
              ? Math.round(entry.responseEnd - entry.responseStart)
              : null,
          transferBytes: entry.transferSize || 0,
          encodedBytes: entry.encodedBodySize || 0,
          decodedBytes: entry.decodedBodySize || 0,
          cacheStatus: entry.transferSize === 0
            ? 'unknown_or_local_reuse'
            : entry.transferSize <= 300 ? 'headers_only_or_revalidated' : 'body_transfer_reported',
          responseStatus: entry.responseStatus || null,
          deliveryType: entry.deliveryType || null,
          protocol: entry.nextHopProtocol || 'unknown',
        };
      });
    startupTiming.engineResourceTimingsJson = JSON.stringify(engineResources);
    markStartup('engine_initialize_complete', {
      engineInitializeCompleteMs: startupTiming.engineInitializeCompleteMs,
      engineResourceCount: engineResources.length,
    });

    startupTiming.runAppStartMs = performance.now();
    markStartup('flutter_run_app_start', {
      runAppStartMs: startupTiming.runAppStartMs,
    });
    await appRunner.runApp();
    startupTiming.runAppCompleteMs = performance.now();
    markStartup('flutter_run_app_complete', {
      runAppCompleteMs: startupTiming.runAppCompleteMs,
    });
    window.dispatchEvent(new CustomEvent('or-app-run-app-complete'));
  },
});
