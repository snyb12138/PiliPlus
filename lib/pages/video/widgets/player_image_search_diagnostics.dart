import 'dart:convert';

// Temporary, opt-in instrumentation. Remove with the diagnostics menu before
// image search ships. It measures only actions already taken in the webpage.
const imageSearchDiagnosticsStart = r'''
(() => {
  if (window.top !== window || location.origin !== 'https://soutubot.moe') {
    return false;
  }
  const byId = (id) => document.getElementById(id);
  const file = byId('file-input'), submit = byId('submit-search');
  const form = byId('search-form'), loading = byId('results-loading');
  const summary = byId('result-summary'), error = byId('results-error');
  const preview = byId('query-preview');
  if (!file || !submit || !form || !loading || !summary || !error || !preview) {
    return false;
  }
  const key = '__piliPlusImageSearchDiagnostics';
  if (window[key]) return true;
  const now = () => performance.now();
  const visible = (el) => !el.hidden && !el.classList.contains('is-hidden');
  const events = new AbortController();
  const signal = events.signal;
  let choice = null, selectionMs = null, selectedBytes = null, sample = null;
  const newSample = () => ({
    submitted: now(), attempts: 0, upload: null, result: null, loading: false,
  });

  file.addEventListener('change', () => {
    const chosen = file.files?.[0];
    if (!chosen) return;
    choice = now();
    selectionMs = null;
    selectedBytes = chosen.size;
    sample = null;
  }, {capture: true, signal});
  form.addEventListener('submit', () => {
    if (!submit.disabled) sample = newSample();
  }, {capture: true, signal});

  const observer = new MutationObserver(() => {
    if (choice !== null && preview.getAttribute('src')) {
      selectionMs = now() - choice;
      choice = null;
    }
    if (visible(loading)) {
      // Also handles the site's automatic search after choosing a file.
      if (!sample || sample.result !== null) sample = newSample();
      sample.loading = true;
    } else if (sample?.loading && sample.result === null) {
      if (visible(error) && error.textContent.trim()) {
        sample.result = {ms: now() - sample.submitted, ok: false};
      } else if (summary.textContent.trim()) {
        sample.result = {ms: now() - sample.submitted, ok: true};
      }
    }
  });
  observer.observe(preview, {attributes: true, attributeFilter: ['src']});
  for (const el of [loading, summary, error]) {
    observer.observe(el, {attributes: true, attributeFilter: ['class', 'hidden'],
      childList: true, characterData: true, subtree: true});
  }

  const proto = XMLHttpRequest.prototype;
  const open = proto.open;
  function observeOpen(method, url) {
    const value = Reflect.apply(open, this, arguments);
    try {
      if (String(method).toUpperCase() !== 'POST') return value;
      const request = new URL(url, location.href);
      if (request.origin !== location.origin ||
          !/^\/api\/search(?:\/jobs\/[^/]+)?\/?$/.test(request.pathname)) return value;
      if (!sample || sample.result !== null) {
        if (!visible(loading)) return value;
        sample = newSample();
        sample.loading = true;
      }
      const active = sample;
      let attempt = null;
      this.upload.addEventListener('loadstart', () => {
        active.attempts++;
        attempt = {start: now(), ms: null, bytes: null};
        active.upload = attempt;
      }, {once: true, signal});
      this.upload.addEventListener('load', (event) => {
        if (!attempt) return;
        attempt.ms = now() - attempt.start;
        if (event.lengthComputable && event.total > 0) attempt.bytes = event.total;
      }, {once: true, signal});
    } catch (_) {
      // Never read or modify the body, headers, response, or job ID.
    }
    return value;
  }
  proto.open = observeOpen;
  if (proto.open !== observeOpen) {
    events.abort();
    observer.disconnect();
    return false;
  }

  window[key] = {
    read() {
      const navMs = performance.getEntriesByType('navigation')[0]?.loadEventEnd || null;
      const upload = sample?.upload, result = sample?.result;
      return JSON.stringify({
        navMs, selectionMs, selectedBytes, submitMs: result?.ms ?? null,
        ok: result?.ok ?? null, attempts: sample?.attempts ?? 0,
        uploadMs: upload?.ms ?? null, uploadBytes: upload?.bytes ?? null,
        waitMs: upload?.ms != null && result
          ? Math.max(0, sample.submitted + result.ms - upload.start - upload.ms) : null,
      });
    },
    stop() {
      events.abort();
      observer.disconnect();
      if (proto.open === observeOpen) proto.open = open;
      delete window[key];
    },
  };
  return true;
})()
''';

const imageSearchDiagnosticsRead = r'''
(() => {
  if (window.top !== window || location.origin !== 'https://soutubot.moe') return null;
  return window.__piliPlusImageSearchDiagnostics?.read() ?? null;
})()
''';

const imageSearchDiagnosticsStop = r'''
(() => {
  if (window.top !== window || location.origin !== 'https://soutubot.moe') return;
  window.__piliPlusImageSearchDiagnostics?.stop();
})()
''';

String? imageSearchDiagnosticsReport(Object? input) {
  for (var i = 0; i < 2 && input is String; i++) {
    try {
      input = jsonDecode(input);
    } on FormatException {
      return null;
    }
  }
  if (input is! Map) return null;
  final data = input;
  int? number(String key) {
    final value = data[key];
    return value is num && value.isFinite && value >= 0 ? value.round() : null;
  }

  String time(String key) {
    final ms = number(key);
    return ms == null ? '未记录' : '$ms ms';
  }

  String size(String key) {
    final bytes = number(key);
    return bytes == null ? '未记录' : '${(bytes / 1024).toStringAsFixed(1)} KiB';
  }

  final outcome = switch (data['ok']) {
    true => '返回结果（含无匹配）',
    false => '网页报错',
    _ => '未结束或未记录',
  };
  return [
    'SOUTUBot 搜图测速',
    '网页加载：${time('navMs')}',
    '选图 → 网页处理完成：${time('selectionMs')}',
    '选图大小：${size('selectedBytes')}',
    '上传（最后一次尝试）：${time('uploadMs')} / ${size('uploadBytes')}',
    '上传尝试：${number('attempts') ?? 0}',
    '最后一次上传完成 → 网页显示结果或错误：${time('waitMs')}',
    '网页开始搜索 → 显示结果或错误：${time('submitMs')}',
    '状态：$outcome',
  ].join('\n');
}
