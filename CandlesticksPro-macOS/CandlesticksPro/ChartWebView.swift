import SwiftUI
import WebKit

// MARK: - ChartWebView
// Wraps a WKWebView that renders TradingView Lightweight Charts.
// Swift fetches analysis data from Flask and pushes it to the chart
// via evaluateJavaScript("window.renderChart(jsonData)").

struct ChartWebView: NSViewRepresentable {
    let serverURL: String
    let ticker: String
    let interval: String
    let analysis: AnalysisResponse?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        // Allow local and remote content
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")

        // Load the chart HTML
        let html = Self.chartHTML
        webView.loadHTMLString(html, baseURL: URL(string: serverURL))
        context.coordinator.webView = webView
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        guard let data = analysis else { return }
        // Only push when data changes
        guard context.coordinator.lastTicker != data.ticker ||
              context.coordinator.lastInterval != data.interval else { return }
        context.coordinator.lastTicker   = data.ticker
        context.coordinator.lastInterval = data.interval

        pushDataToChart(webView: webView, data: data)
    }

    private func pushDataToChart(webView: WKWebView, data: AnalysisResponse) {
        guard let jsonData = try? JSONEncoder().encode(data),
              let jsonStr = String(data: jsonData, encoding: .utf8) else { return }
        let js = "if(window.renderChart) { window.renderChart(\(jsonStr)); }"
        // Retry a few times if the page isn't ready yet
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, WKNavigationDelegate {
        weak var webView: WKWebView?
        var lastTicker: String = ""
        var lastInterval: String = ""

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Page ready — data will be pushed in updateNSView
        }
    }

    // MARK: - Embedded chart HTML

    static let chartHTML = """
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<script src="https://cdn.jsdelivr.net/npm/lightweight-charts@4.1.0/dist/lightweight-charts.standalone.production.js"></script>
<style>
  :root {
    --bg: #0a0e17; --border: #1e2d3d;
    --green: #22c55e; --red: #ef4444;
    --cyan: #06b6d4; --yellow: #eab308;
    --purple: #a855f7; --orange: #f97316;
    --text: #94a3b8; --dim: #334155;
  }
  * { margin:0; padding:0; box-sizing:border-box; }
  html, body { width:100%; height:100%; background:var(--bg); overflow:hidden; }
  #wrapper { display:flex; flex-direction:column; width:100%; height:100%; }
  #main-chart { flex:1; min-height:0; }
  #sub-row { display:grid; grid-template-columns:1fr 1fr; height:110px; border-top:1px solid var(--border); }
  .sub-chart { position:relative; border-right:1px solid var(--border); overflow:hidden; }
  .sub-chart:last-child { border-right:none; }
  .sub-label {
    position:absolute; top:4px; left:8px; z-index:10;
    font-size:10px; color:var(--text);
    font-family:'SF Mono','Fira Code',monospace;
    text-transform:uppercase; letter-spacing:1px;
    pointer-events:none;
  }
  #empty-state {
    display:flex; align-items:center; justify-content:center;
    height:100%; color:var(--text);
    font-family:'SF Mono','Fira Code',monospace; font-size:14px;
  }
</style>
</head>
<body>
<div id="wrapper">
  <div id="main-chart">
    <div id="empty-state">Waiting for analysis data...</div>
  </div>
  <div id="sub-row">
    <div class="sub-chart" id="rsi-wrap"><div class="sub-label">RSI (14)</div></div>
    <div class="sub-chart" id="macd-wrap"><div class="sub-label">MACD</div></div>
  </div>
</div>
<script>
// ── Chart instances ────────────────────────────────────────────
let mainChart, candleSeries, volSeries;
let rsiChart, rsiSeries;
let macdChart, macdLine, macdSignal, macdHist;
let overlayMap = {};
let chartsReady = false;

const OVERLAY_COLORS = {
  SMA_20:'#eab308', SMA_50:'#a855f7', SMA_200:'#f97316',
  EMA_9:'#06b6d4', EMA_21:'#3b82f6',
  BB_Upper:'#475569', BB_Middle:'#475569', BB_Lower:'#475569'
};

function parseTime(iso) {
  return Math.floor(new Date(iso).getTime() / 1000);
}

function initCharts() {
  const mainEl   = document.getElementById('main-chart');
  const rsiEl    = document.getElementById('rsi-wrap');
  const macdEl   = document.getElementById('macd-wrap');
  mainEl.innerHTML = '';

  const baseOpts = {
    layout: { background:{ type:'solid', color:'#0a0e17' }, textColor:'#64748b',
               fontFamily:"'SF Mono','Fira Code',monospace" },
    grid: { vertLines:{ color:'#1a2332' }, horzLines:{ color:'#1a2332' } },
    rightPriceScale: { borderColor:'#2a3a4e' },
    timeScale: { borderColor:'#2a3a4e', timeVisible:true },
    crosshair: { mode:1 },
  };

  mainChart = LightweightCharts.createChart(mainEl, {
    ...baseOpts,
    width: mainEl.clientWidth,
    height: mainEl.clientHeight,
  });

  candleSeries = mainChart.addCandlestickSeries({
    upColor:'#22c55e', downColor:'#ef4444',
    borderUpColor:'#22c55e', borderDownColor:'#ef4444',
    wickUpColor:'#22c55e', wickDownColor:'#ef4444',
  });

  volSeries = mainChart.addHistogramSeries({
    priceFormat: { type:'volume' },
    priceScaleId: 'vol',
  });
  mainChart.priceScale('vol').applyOptions({ scaleMargins:{ top:0.85, bottom:0 } });

  // RSI
  rsiChart = LightweightCharts.createChart(rsiEl, {
    ...baseOpts,
    width: rsiEl.clientWidth, height: 110,
    timeScale: { visible:false },
    layout: { ...baseOpts.layout, fontSize:10 },
  });
  rsiSeries = rsiChart.addLineSeries({ color:'#a855f7', lineWidth:1.5 });

  // MACD
  macdChart = LightweightCharts.createChart(macdEl, {
    ...baseOpts,
    width: macdEl.clientWidth, height: 110,
    timeScale: { visible:false },
    layout: { ...baseOpts.layout, fontSize:10 },
  });
  macdLine   = macdChart.addLineSeries({ color:'#3b82f6', lineWidth:1.5 });
  macdSignal = macdChart.addLineSeries({ color:'#f97316', lineWidth:1.5 });
  macdHist   = macdChart.addHistogramSeries();

  // Resize observer
  const ro = new ResizeObserver(() => {
    mainChart.applyOptions({ width:mainEl.clientWidth, height:mainEl.clientHeight });
    rsiChart.applyOptions({ width:rsiEl.clientWidth });
    macdChart.applyOptions({ width:macdEl.clientWidth });
  });
  ro.observe(mainEl); ro.observe(rsiEl); ro.observe(macdEl);
  chartsReady = true;
}

// ── Main render function called from Swift ─────────────────────
window.renderChart = function(data) {
  if (!chartsReady) initCharts();

  // Candles
  const candles = data.candles.map(c => ({
    time: parseTime(c.time), open:c.open, high:c.high, low:c.low, close:c.close
  }));
  candleSeries.setData(candles);

  // Volume
  volSeries.setData(data.candles.map(c => ({
    time: parseTime(c.time), value:c.volume,
    color: c.close >= c.open ? 'rgba(34,197,94,0.25)' : 'rgba(239,68,68,0.25)'
  })));

  // Overlays — remove old, add new
  Object.values(overlayMap).forEach(s => { try { mainChart.removeSeries(s); } catch(e){} });
  overlayMap = {};
  for (const [key, vals] of Object.entries(data.overlays || {})) {
    const pts = vals.filter(v => v.value !== null)
                    .map(v => ({ time:parseTime(v.time), value:v.value }));
    if (pts.length < 2) continue;
    const s = mainChart.addLineSeries({
      color: OVERLAY_COLORS[key] || '#888',
      lineWidth: key.startsWith('BB_') ? 1 : 1.5,
      lineStyle: key.startsWith('BB_') ? 2 : 0,
      crosshairMarkerVisible: false,
      priceLineVisible: false,
      lastValueVisible: false,
    });
    s.setData(pts);
    overlayMap[key] = s;
  }
  mainChart.timeScale().fitContent();

  // RSI
  const rsiData = (data.sub_indicators?.RSI || [])
    .filter(v => v.value !== null)
    .map(v => ({ time:parseTime(v.time), value:v.value }));
  if (rsiData.length) { rsiSeries.setData(rsiData); rsiChart.timeScale().fitContent(); }

  // MACD
  const macdData = (data.sub_indicators?.MACD || [])
    .filter(v => v.value !== null)
    .map(v => ({ time:parseTime(v.time), value:v.value }));
  if (macdData.length) {
    macdLine.setData(macdData);
    const sigData = (data.sub_indicators?.MACD_Signal || [])
      .filter(v => v.value !== null)
      .map(v => ({ time:parseTime(v.time), value:v.value }));
    macdSignal.setData(sigData);
    const histData = (data.sub_indicators?.MACD_Hist || [])
      .filter(v => v.value !== null)
      .map(v => ({ time:parseTime(v.time), value:v.value,
                   color: v.value >= 0 ? 'rgba(34,197,94,0.55)' : 'rgba(239,68,68,0.55)' }));
    macdHist.setData(histData);
    macdChart.timeScale().fitContent();
  }
};

// Initialize on load
initCharts();
</script>
</body>
</html>
"""
}
