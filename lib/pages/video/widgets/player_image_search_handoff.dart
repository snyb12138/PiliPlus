import 'dart:convert';
import 'dart:typed_data';

// Called only after the user taps the native search button. SOUTUBot may
// submit as a side effect of selecting a file, so never call this on page load.
String? imageSearchHandoffScript(Uint8List image) {
  if (image.length < 8 || image.length > 5 * 1024 * 1024) return null;
  const pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];
  for (var i = 0; i < pngSignature.length; i++) {
    if (image[i] != pngSignature[i]) return null;
  }
  return _handoffSource.replaceFirst(
    'PILIPLUS_PNG',
    jsonEncode(base64Encode(image)),
  );
}

const _handoffSource = r'''
(() => {
  if (window.top !== window || location.origin !== 'https://soutubot.moe' ||
      location.pathname !== '/') return false;
  const form = document.getElementById('search-form');
  const view = document.getElementById('search-view');
  const input = form?.querySelector('input#file-input[type=file]');
  const preview = document.getElementById('query-preview');
  if (!input || !view || view.hidden || view.classList.contains('is-hidden') ||
      input.files?.length || preview?.getAttribute('src')) return false;
  try {
    const binary = atob(PILIPLUS_PNG);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    const transfer = new DataTransfer();
    transfer.items.add(new File([bytes], 'PiliPlus-crop.png', {type: 'image/png'}));
    input.files = transfer.files;
    if (input.files?.length !== 1) return false;
    input.dispatchEvent(new Event('change', {bubbles: true}));
    return true;
  } catch (_) {
    return false;
  }
})()
''';
