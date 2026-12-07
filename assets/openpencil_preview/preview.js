import { createViewer } from './viewer.js?v=3';

const canvas = document.getElementById('preview');
let backgroundCanvas = document.getElementById('worker-preview');
const viewport = document.getElementById('viewport');
const directory = document.getElementById('directory-links');
const controls = document.getElementById('controls');
const sidebar = document.getElementById('page-sidebar');
const sidebarTitle = document.getElementById('sidebar-title');
const showPages = document.getElementById('show-pages');
const hidePages = document.getElementById('hide-pages');
const sidebarScrim = document.getElementById('sidebar-scrim');
const pages = document.getElementById('pages');
const status = document.getElementById('status');
const statusText = document.getElementById('status-text');
const fitButton = document.getElementById('fit');
const zoomOut = document.getElementById('zoom-out');
const zoomIn = document.getElementById('zoom-in');
const zoomLevel = document.getElementById('zoom-level');
const appearance = new URLSearchParams(location.search);
const chinese = (appearance.get('lang') || navigator.language).toLowerCase().startsWith('zh');
const label = (en, zh) => chinese ? zh : en;
const loading = label('Loading design…', '正在加载设计稿…');
const compact = matchMedia('(max-width: 639px)');
let sidebarOpen = !compact.matches;
let worker;
let backgroundRenderer = false;
let documentPages = [];
let pageIndex = 0;
let pageRequest = 0;
let viewer;
let viewerPromise;

document.documentElement.lang = chinese ? 'zh' : 'en';
applyTheme(appearance.get('theme'));
sidebarTitle.textContent = label('Pages', '页面');
canvas.setAttribute('aria-label', label('OpenPencil preview', 'OpenPencil 预览'));
backgroundCanvas.setAttribute('aria-label', canvas.getAttribute('aria-label'));
controls.setAttribute('aria-label', label('Canvas controls', '画布工具'));
fitButton.textContent = label('Fit', '适应');
for (const [button, text] of [
  [showPages, label('Show pages', '展开页面侧栏')],
  [hidePages, label('Hide pages', '收起页面侧栏')],
  [fitButton, label('Fit to canvas', '适应画布')],
  [zoomOut, label('Zoom out', '缩小')],
  [zoomIn, label('Zoom in', '放大')],
]) {
  button.title = text;
  button.setAttribute('aria-label', text);
}
setStatus(loading, true);

function applyTheme(theme) {
  if (theme === 'dark' || theme === 'light') {
    document.documentElement.style.colorScheme = theme;
  }
}

function setSidebarOpen(open, moveFocus = false) {
  sidebarOpen = open;
  const hasPages = !controls.hidden && documentPages.length > 1;
  sidebar.hidden = !hasPages || !open;
  showPages.hidden = !hasPages || open;
  showPages.setAttribute('aria-expanded', String(!sidebar.hidden));
  sidebarScrim.hidden = sidebar.hidden || !compact.matches;
  if (!hasPages) return;
  if (open) {
    const current = pages.querySelector('[aria-current="page"]');
    current?.scrollIntoView({ block: 'nearest' });
    if (moveFocus) (current ?? hidePages).focus({ preventScroll: true });
  } else if (moveFocus) {
    showPages.focus({ preventScroll: true });
  }
}

function buildPageList() {
  pages.replaceChildren(...documentPages.map((page, index) => {
    const item = document.createElement('li');
    const button = document.createElement('button');
    const name = document.createElement('span');
    button.type = 'button';
    button.className = 'page-button';
    button.title = page.name || page.id || String(index + 1);
    name.className = 'page-name';
    name.textContent = button.title;
    button.append(name);
    item.append(button);
    button.addEventListener('click', () => {
      selectPage(index);
      if (compact.matches) setSidebarOpen(false, true);
    });
    return item;
  }));
}

function setStatus(message, pending = false) {
  statusText.textContent = message;
  status.hidden = !message;
  status.toggleAttribute('data-loading', pending);
  canvas.setAttribute('aria-busy', String(pending));
  backgroundCanvas.setAttribute('aria-busy', String(pending));
  for (const button of [fitButton, zoomOut, zoomIn]) button.disabled = Boolean(message);
  if (message) zoomLevel.textContent = '—';
}

function viewportSize() {
  const height = viewport.clientHeight;
  return {
    width: viewport.clientWidth,
    height,
    fitHeight: controls.hidden ? height : Math.max(1, controls.offsetTop),
    pixelRatio: window.devicePixelRatio || 1,
  };
}

function fit() {
  const size = viewportSize();
  if (!size.width || !size.height) return;
  if (backgroundRenderer) worker.postMessage({ type: 'resize', size });
  else viewer?.zoomToFit(size.width, size.fitHeight);
}

function changeViewport(method, ...args) {
  if (!status.hidden) return;
  if (backgroundRenderer) worker.postMessage({ type: 'viewport', method, args });
  else viewer?.[method](...args);
}

function updateViewport({ panX, panY, zoom }) {
  if (status.hidden) {
    const percentage = `${Math.round(zoom * 100)}%`;
    if (zoomLevel.textContent !== percentage) zoomLevel.textContent = percentage;
  }
  if (!directory.hidden) {
    directory.style.transform = `translate(${panX}px, ${panY}px) scale(${zoom})`;
  }
}

function showDirectory(links, position) {
  directory.replaceChildren(...links.map(link => {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'directory-link';
    button.style.left = `${link.x}px`;
    button.style.top = `${link.y}px`;
    button.style.fontSize = `${link.fontSize}px`;
    button.style.fontFamily = `"${link.fontFamily}", sans-serif`;
    button.textContent = link.text;
    button.title = link.title;
    button.setAttribute('aria-label', link.title);
    button.addEventListener('click', () => selectPage(link.index));
    return button;
  }));
  directory.hidden = !links.length;
  updateViewport(position);
}

function selectPage(index) {
  if (!worker || index < 0 || index >= Math.max(1, documentPages.length)) return;
  if (index === pageIndex && status.hidden) return;
  pageIndex = index;
  pages.querySelector('[aria-current="page"]')?.removeAttribute('aria-current');
  const current = pages.children[index]?.firstElementChild;
  current?.setAttribute('aria-current', 'page');
  if (!sidebar.hidden) current?.scrollIntoView({ block: 'nearest' });
  directory.hidden = true;
  setStatus(documentPages.length > 1 ? label('Loading page…', '正在加载页面…') : loading, true);
  worker.postMessage({ type: 'page', index, request: ++pageRequest });
}

function showError(error) {
  canvas.hidden = true;
  backgroundCanvas.hidden = true;
  directory.hidden = true;
  setStatus(label('Could not open this design.', '无法打开此设计稿。'));
  console.error(error);
}

function getViewer() {
  viewerPromise ??= createViewer({
    canvas,
    wasmUrl: new URL('./viewer.wasm', import.meta.url).href,
  }).then(instance => {
    instance.on('viewportchange', () => updateViewport(instance.viewport));
    return instance;
  }).catch(error => {
    viewerPromise = undefined;
    throw error;
  });
  return viewerPromise;
}

function afterPaint() {
  return new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
}

async function drawPage(data, sourceWorker) {
  const current = () => sourceWorker === worker && data.request === pageRequest;
  if (!current()) return;
  if (data.document === null) {
    canvas.hidden = true;
    backgroundCanvas.hidden = true;
    setStatus(label('This page has no artboards.', '此页面没有画板。'));
    return;
  }
  try {
    canvas.hidden = false;
    backgroundCanvas.hidden = true;
    const instance = await getViewer();
    // Let the browser paint the loading state before the SDK lays out the page.
    await afterPaint();
    if (!current()) return;
    viewer = instance;
    viewer.load(data.document);
    fit();
    await afterPaint();
    if (!current()) return;
    setStatus('');
    showDirectory(data.links, viewer.viewport);
  } catch (error) {
    if (current()) showError(error);
  }
}

function loadDocument(text) {
  const previous = documentPages[pageIndex]?.id;
  worker?.terminate();
  worker = undefined;
  backgroundRenderer = false;
  setStatus(loading, true);
  controls.hidden = true;
  setSidebarOpen(sidebarOpen);
  directory.hidden = true;
  try {
    const sourceWorker = new Worker(new URL('./document_worker.js?v=3', import.meta.url));
    worker = sourceWorker;
    sourceWorker.addEventListener('message', ({ data }) => {
      if (sourceWorker !== worker) return;
      if (data.type === 'opened') {
        documentPages = data.pages;
        buildPageList();
        let index = documentPages.findIndex(page => previous !== undefined && page.id === previous);
        if (index < 0) {
          const active = data.activeIndex;
          index = Number.isInteger(active) && active >= 0 && active < documentPages.length ? active : 0;
        }
        controls.hidden = false;
        setSidebarOpen(sidebarOpen);
        fit();
        selectPage(index);
      } else if (data.type === 'page') {
        void drawPage(data, sourceWorker);
      } else if (data.type === 'main-renderer') {
        backgroundRenderer = false;
      } else if (data.type === 'frame' && data.request === pageRequest) {
        if (data.links) {
          canvas.hidden = true;
          backgroundCanvas.hidden = false;
          setStatus('');
          showDirectory(data.links, data.viewport);
        } else {
          updateViewport(data.viewport);
        }
      } else if (data.type === 'error' && (data.request === undefined || data.request === pageRequest)) {
        showError(data.message);
      }
    });
    sourceWorker.addEventListener('error', error => {
      if (sourceWorker === worker) showError(error);
    });
    // Transfer a fresh canvas on every document load. Keep a separate canvas
    // available for environments that cannot run WebGL inside a worker.
    const nextCanvas = backgroundCanvas.cloneNode(false);
    nextCanvas.hidden = true;
    backgroundCanvas.replaceWith(nextCanvas);
    backgroundCanvas = nextCanvas;
    let offscreen;
    try {
      offscreen = backgroundCanvas.transferControlToOffscreen?.();
    } catch (_) {
      // WebView implementations may expose the API without supporting transfer.
    }
    const message = { type: 'open', document: text, size: viewportSize() };
    if (offscreen) {
      try {
        sourceWorker.postMessage({ ...message, canvas: offscreen }, [offscreen]);
        backgroundRenderer = true;
        return;
      } catch (_) {
        // Keep the document worker even when transferring the canvas fails.
      }
    }
    sourceWorker.postMessage(message);
  } catch (error) {
    showError(error);
  }
}

showPages.addEventListener('click', () => setSidebarOpen(true, true));
hidePages.addEventListener('click', () => setSidebarOpen(false, true));
sidebarScrim.addEventListener('click', () => setSidebarOpen(false, true));
function onLayoutChange() {
  setSidebarOpen(!compact.matches, sidebar.contains(document.activeElement));
}
compact.addEventListener?.('change', onLayoutChange);
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !sidebarScrim.hidden) {
    event.preventDefault();
    setSidebarOpen(false, true);
  }
});
fitButton.addEventListener('click', fit);
zoomOut.addEventListener('click', () => changeViewport('zoomBy', 1 / 1.25));
zoomIn.addEventListener('click', () => changeViewport('zoomBy', 1.25));
viewport.addEventListener('wheel', event => {
  if (!status.hidden || event.target === sidebarScrim) return;
  event.preventDefault();
  const { left, top } = viewport.getBoundingClientRect();
  changeViewport('forwardWheel', event.deltaX, event.deltaY,
    event.ctrlKey || event.metaKey, event.clientX - left, event.clientY - top);
}, { passive: false });

let drag;
viewport.addEventListener('pointerdown', event => {
  if (!status.hidden || !event.isPrimary || event.button !== 0 ||
      !(event.target instanceof HTMLCanvasElement)) return;
  viewport.setPointerCapture(event.pointerId);
  drag = { id: event.pointerId, x: event.clientX, y: event.clientY };
});
viewport.addEventListener('pointermove', event => {
  if (drag?.id !== event.pointerId) return;
  changeViewport('panBy', event.clientX - drag.x, event.clientY - drag.y);
  drag.x = event.clientX;
  drag.y = event.clientY;
});
viewport.addEventListener('lostpointercapture', () => { drag = undefined; });
const size = new ResizeObserver(fit);
size.observe(viewport);

let resolution;
function watchPixelRatio() {
  resolution?.removeEventListener?.('change', onPixelRatioChange);
  resolution = matchMedia(`(resolution: ${window.devicePixelRatio}dppx)`);
  resolution.addEventListener?.('change', onPixelRatioChange);
}
function onPixelRatioChange() {
  watchPixelRatio();
  if (backgroundRenderer) worker.postMessage({ type: 'redraw', size: viewportSize() });
  else if (viewer) viewer.setViewport(viewer.viewport);
}
watchPixelRatio();

if (window.parent !== window) {
  window.addEventListener('message', event => {
    if (event.source !== window.parent || event.origin !== location.origin) return;
    if (event.data?.type === 'omni-openpencil-theme') {
      applyTheme(event.data.theme);
    } else if (event.data?.type === 'omni-openpencil-document' &&
        typeof event.data.document === 'string') {
      loadDocument(event.data.document);
    }
  });
  window.parent.postMessage({ type: 'omni-openpencil-ready' }, location.origin);
} else {
  fetch('./document.op', { cache: 'no-store' })
    .then(response => {
      if (!response.ok) throw new Error('Unable to read design file');
      return response.text();
    })
    .then(loadDocument)
    .catch(showError);
}

window.addEventListener('pagehide', () => {
  worker?.terminate();
  worker = undefined;
  size.disconnect();
  compact.removeEventListener?.('change', onLayoutChange);
  resolution.removeEventListener?.('change', onPixelRatioChange);
  void viewerPromise?.then(instance => instance.destroy()).catch(() => {});
});
