'use strict';
const query = new URLSearchParams(location.search);
const id = query.get('requestId');
const status = query.get('status');
const area = document.getElementById('receipt');
const copy = document.getElementById('copy');
const state = document.getElementById('state');
history.replaceState(null, '', location.pathname);
let value;
if (/^[A-Za-z0-9_-]{20,100}$/.test(id || '')) {
  if (status === 'success') {
    const raw = query.get('result');
    try {
      const receipt = raw && raw.length <= 12000 ? JSON.parse(raw) : null;
      if (receipt?.version === 1 && receipt?.requestId === id && Array.isArray(receipt.results)) {
        value = JSON.stringify(receipt);
      }
    } catch (_) {}
  } else if (status === 'error' || status === 'cancel') {
    value = JSON.stringify({ requestId: id, status });
  }
}
if (value) {
  area.value = value;
  copy.disabled = false;
  copy.onclick = async () => {
    try {
      await navigator.clipboard.writeText(value);
      state.textContent = 'コピーしました。ホーム画面の OR-APP に戻ってください。';
    } catch (_) {
      area.select();
      state.textContent = '選択済みの結果を手動でコピーしてください。';
    }
  };
} else {
  state.textContent = '有効な結果がありません。OR-APP は同期済みとして扱いません。';
}
