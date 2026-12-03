const productsEl = document.getElementById('products');
const messageEl = document.getElementById('message');
const versionEl = document.getElementById('version');

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (ch) => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;',
  }[ch]));
}

async function loadVersion() {
  try {
    const res = await fetch('/api/version', { cache: 'no-store' });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    versionEl.textContent = data.version || 'v?';
  } catch {
    versionEl.textContent = 'sin conexión';
  }
}

async function loadProducts() {
  productsEl.innerHTML = '<li class="empty">Cargando...</li>';
  try {
    const res = await fetch('/api/products', { cache: 'no-store' });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const products = await res.json();

    if (!Array.isArray(products) || products.length === 0) {
      productsEl.innerHTML = '<li class="empty">Aún no hay productos. Agrega el primero.</li>';
      return;
    }

    productsEl.innerHTML = products.map((p) => `
      <li class="product">
        <span class="product-name">${escapeHtml(p.name)}</span>
        <span class="product-price">S/ ${Number(p.price).toFixed(2)}</span>
      </li>
    `).join('');
  } catch (err) {
    productsEl.innerHTML = `<li class="empty error">No se pudo cargar el catálogo: ${escapeHtml(err.message)}</li>`;
  }
}

document.getElementById('product-form').addEventListener('submit', async (event) => {
  event.preventDefault();

  const name = document.getElementById('name').value.trim();
  const price = Number(document.getElementById('price').value);

  messageEl.textContent = 'Guardando...';
  messageEl.className = 'message';

  try {
    const res = await fetch('/api/products', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name, price }),
    });

    if (!res.ok) {
      const data = await res.json().catch(() => ({}));
      throw new Error(data.error || `HTTP ${res.status}`);
    }

    messageEl.textContent = 'Producto agregado correctamente.';
    messageEl.className = 'message ok';
    event.target.reset();
    await loadProducts();
  } catch (err) {
    messageEl.textContent = `Error: ${err.message}`;
    messageEl.className = 'message error';
  }
});

loadVersion();
loadProducts();
