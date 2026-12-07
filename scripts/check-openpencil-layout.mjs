import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { scanActionAlignment, visibleLayers } from './openpencil-action-alignment.mjs';
import {
  categoryNavigationId, compactNavigationId, drawerNavigationId, expandedNavigationId, navigationGrids, navigationRows,
} from './openpencil-navigation-layout.mjs';

export function validateLayout(design) {
  const sharedPageId = 'omni-page-01';
  const components = design.pages?.find(page => page.id === sharedPageId)?.children;
  if (!Array.isArray(components)) {
    throw new Error('Use the paged OpenPencil document with the shared components in 01 公共组件.');
  }
  const statusId = 'auth-phone-status';
  const wideStatusId = 'auth-phone-status-wide';
  const backId = 'auth-back';
  const windowControlsId = 'workspace-window-controls';
  const composerFieldId = 'shared-message-composer-field';
  const homeComposerId = 'home-assistant-composer';
  const dialogSurfaceId = 'shared-dialog-surface';
  const sheetSurfaceId = 'shared-bottom-sheet-surface';
  const drawerSurfaceId = 'shared-drawer-surface';
  const menuSurfaceId = 'shared-popup-menu-surface';
  const floatingSurfaceId = 'shared-anchored-panel-surface';
  const scrimId = 'shared-overlay-scrim';
  const popupTriggerId = 'shared-popup-menu-trigger';
  const popupItemId = 'shared-popup-menu-item';
  const panelSurfaces = new Set([dialogSurfaceId, sheetSurfaceId, drawerSurfaceId, menuSurfaceId, floatingSurfaceId]);
  const overlaySurfaces = new Set([...panelSurfaces, scrimId]);
  const sessionComponents = new Map([
    ['flutter-session-13', [1440, 40]],
    ['flutter-session-15', [208, 860]],
    ['flutter-session-7', [1232, 67]],
    ['flutter-session-1', [390, 67]],
    ['flutter-session-9', [1232, 132]],
    ['flutter-session-11', [1232, 132]],
    ['flutter-session-3', [390, 74]],
    ['flutter-session-5', [390, 74]],
    ['actual-focused-mobile-composer', [358, 114]],
  ]);
  const errors = [];
  const imageSources = new Set();
  const nodesById = new Map();
  const componentsById = new Map();

  function indexNodes(nodes, index) {
    for (const node of nodes) {
      if (node.id) index.set(node.id, node);
      indexNodes(node.children ?? [], index);
    }
  }

  for (const page of design.pages) indexNodes(page.children, nodesById);
  indexNodes(components, componentsById);
  const windowBarIds = new Set([...nodesById.values()].filter(node => node.reusable &&
    node.children?.some(child => child.ref === windowControlsId)).map(node => node.id));

  const status = componentsById.get(statusId);
  const back = componentsById.get(backId);
  const wideStatus = componentsById.get(wideStatusId);

  const material3Roles = [
    'primary', 'on-primary', 'primary-container', 'on-primary-container',
    'secondary', 'on-secondary', 'secondary-container', 'on-secondary-container',
    'tertiary', 'on-tertiary', 'tertiary-container', 'on-tertiary-container',
    'error', 'on-error', 'error-container', 'on-error-container',
    'surface', 'surface-dim', 'surface-bright', 'surface-container-lowest',
    'surface-container-low', 'surface-container', 'surface-container-high',
    'surface-container-highest', 'on-surface', 'surface-variant',
    'on-surface-variant', 'outline', 'outline-variant', 'inverse-surface',
    'on-inverse-surface', 'inverse-primary', 'scrim', 'shadow',
  ];
  for (const role of material3Roles) {
    check(design.variables?.[`m3-${role}`]?.type === 'color', `m3-${role}`,
      'Material 3 color role must be defined as a color variable');
    check(design.variables?.[`m3-${role}-light`]?.type === 'color', `m3-${role}-light`,
      'Material 3 light role must be defined as a color variable');
    check(design.variables?.[`m3-${role}-dark`]?.type === 'color', `m3-${role}-dark`,
      'Material 3 dark role must be defined as a color variable');
  }
  check(componentsById.has('m3-foundation-light') && componentsById.has('m3-foundation-dark'),
    '01 公共组件', 'Material 3 foundation boards are required');
  check(componentsById.has('component-area-material-icons'), '01 公共组件',
    'Include the shared action icon library');

  function check(condition, location, message) {
    if (!condition) errors.push(`${location} — ${message}`);
  }

  function centered(child, parent) {
    return child.x + child.width / 2 === parent.width / 2 &&
      child.y + child.height / 2 === parent.height / 2;
  }

  function iconCenter(node) {
    return node.y + node.height / 2;
  }

  function checkTextCenter(text, center, path) {
    // Approximate the visible ink of these Noto Sans CJK SC labels. The PNG
    // exports remain the reference for exact font and glyph rendering.
    check(text?.type === 'text' && text.fontFamily === 'Noto Sans CJK SC' &&
      Math.abs(text.y + text.fontSize * 0.75 - center) <= 1.5,
    path, 'Align text with the row centerline');
  }

  function resolveColor(value) {
    if (typeof value !== 'string') return null;
    return value.startsWith('$') ? design.variables?.[value.slice(1)]?.value : value;
  }

  function luminance(value) {
    const color = resolveColor(value);
    if (typeof color !== 'string' || !color.startsWith('#')) return null;
    let hex = color.slice(1);
    if (hex.length === 8) hex = hex.slice(0, 6);
    if (hex.length === 3) hex = hex.split('').map(part => part + part).join('');
    if (hex.length !== 6) return null;
    const channels = [0, 2, 4].map(index => parseInt(hex.slice(index, index + 2), 16) / 255);
    if (channels.some(channel => Number.isNaN(channel))) return null;
    const linear = channels.map(channel => channel <= 0.04045
      ? channel / 12.92
      : ((channel + 0.055) / 1.055) ** 2.4);
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
  }

  function contrastRatio(foreground, background) {
    const first = luminance(foreground);
    const second = luminance(background);
    if (first === null || second === null) return null;
    return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05);
  }

  function colorRole(value) {
    if (typeof value !== 'string' || !value.startsWith('$m3-')) return null;
    const body = value.slice(4);
    const mode = body.endsWith('-dark') ? 'dark' : body.endsWith('-light') ? 'light' : null;
    return mode ? { role: body.slice(0, -(mode.length + 1)), mode } : null;
  }

  function solidRole(node) {
    const surface = node?.type === 'ref' && overlaySurfaces.has(node.ref) ? overlayPaint(node) : node;
    return colorRole(surface?.fill?.find(paint => paint?.type === 'solid')?.color);
  }

  function overlayPaint(node) {
    const id = node.ref + '-paint';
    return { ...nodesById.get(id), ...node.descendants?.[id] };
  }

  function sharedActionIcon(node) {
    return node?.type === 'ref' && /^(material-icon-|brand-(github|figma)-icon$)/.test(node.ref);
  }

  function actionIconVector(node) {
    const vector = nodesById.get(node.ref)?.children?.[0];
    return vector && { ...vector, ...node.descendants?.[vector.id] };
  }

  function checkActionIcon(node, path) {
    const master = nodesById.get(node.ref);
    const source = master?.children?.[0];
    const vector = actionIconVector(node);
    const width = node.width ?? master?.width;
    const height = node.height ?? master?.height;
    const viewport = node.descendants?.[master?.id] ?? master;
    check(master?.reusable && componentsById.has(master.id) && source?.type === 'path' && source.d &&
      master.children.length === 1, path, 'Use a shared vector action icon from 01 公共组件');
    if (!vector) return;
    check(viewport?.width === width && viewport.height === height &&
      vector.d === source.d && vector.x >= 0 && vector.y >= 0 &&
      Math.abs(vector.x + vector.width / 2 - width / 2) <= 0.5 &&
      Math.abs(vector.y + vector.height / 2 - height / 2) <= 0.5 &&
      Math.abs(vector.width * source.height - vector.height * source.width) <= 0.05 &&
      solidRole(vector), path, 'Center the icon, preserve its proportions, and use a theme color');
  }

  function hasBox(node) {
    return [node?.x, node?.y, node?.width, node?.height].every(Number.isFinite);
  }

  function containsBox(container, child) {
    return hasBox(container) && hasBox(child) &&
      container.x <= child.x + 1 && container.y <= child.y + 1 &&
      container.x + container.width >= child.x + child.width - 1 &&
      container.y + container.height >= child.y + child.height - 1;
  }

  function checkFrameOverlaps(frames, path, alignRows = false) {
    for (const [index, first] of frames.entries()) {
      for (const second of frames.slice(index + 1)) {
        const sharesRow = first.y < second.y + second.height && second.y < first.y + first.height;
        if (!sharesRow) continue;
        check(first.x >= second.x + second.width || second.x >= first.x + first.width,
          path, `${first.name} overlaps ${second.name}`);
        if (alignRows) {
          check(first.y === second.y && first.height === second.height,
            path, `${first.name} and ${second.name} must align at the top and bottom`);
        }
      }
    }
  }

  function checkLibraryPanel(panel, path, needsBackground) {
    const children = (panel.children ?? []).filter(child => child.visible !== false && child.opacity !== 0);
    const [first] = children;
    const title = first?.type === 'text' ? first : null;
    check(title?.content?.trim(), path, 'Add a visible panel title before the samples');
    if (needsBackground) check(solidRole(panel), path, 'Use a Material 3 display background');

    const bounds = { x: 0, y: 0, width: panel.width, height: panel.height };
    for (const child of children) {
      if (hasBox(child)) {
        check(containsBox(bounds, child), path, `${child.name} must fit within its panel`);
      }
    }
    if (title) {
      const headingBottom = title.y + title.fontSize * title.lineHeight;
      for (const child of children.slice(1)) {
        check(child.y >= headingBottom, path, `${child.name} must sit below the title`);
      }
    }
  }

  function checkComponentAreas(page) {
    const isSharedPage = page.id === sharedPageId;
    const areas = isSharedPage ? page.children : page.children.filter(node => node.id.startsWith('component-area-'));
    for (const area of areas) {
      const path = `${page.name} / ${area.name}`;
      check(area.name.endsWith(' · 页面组件') === !isSharedPage, path,
        'Keep page component samples on their feature page and label the area 页面组件');
      check(area.type === 'frame' && area.id.startsWith('component-area-'), path,
        'Place shared components inside a named library area');
      if (area.type !== 'frame' || !area.id.startsWith('component-area-')) continue;
      checkLibraryPanel(area, path, true);
      const groups = area.children.filter(child => child.type === 'frame' && child.visible !== false);
      check(groups.length > 0, path, 'Add at least one titled group');
      checkFrameOverlaps(groups.filter(hasBox), path);
      for (const group of groups) {
        const groupPath = `${path} / ${group.name}`;
        checkLibraryPanel(group, groupPath, false);
        const cards = group.children.filter(child => child.type !== 'text');
        check(cards.length > 0, groupPath, 'Add at least one component sample');
        checkFrameOverlaps(cards.filter(hasBox), groupPath, true);
        for (const card of cards) {
          const cardPath = `${groupPath} / ${card.name}`;
          check(card.type === 'frame' && hasBox(card), cardPath, 'Use a bounded display card');
          checkLibraryPanel(card, cardPath, true);
        }
      }
    }
  }

  function checkPaletteSwatches() {
    for (const mode of ['light', 'dark']) {
      const board = componentsById.get(`m3-foundation-${mode}`);
      if (!board) continue;
      const children = new Map(board.children.map(node => [node.id, node]));
      const roles = new Set();
      for (const swatch of board.children.filter(node => node.id.endsWith('-swatch'))) {
        const id = swatch.id.slice(0, -'-swatch'.length);
        const paint = swatch.fill?.find(fill => fill.type === 'solid')?.color;
        const color = colorRole(paint);
        if (color?.mode === mode) roles.add(color.role);
        check(color?.mode === mode && children.get(id + '-name')?.content === color.role &&
          children.get(id + '-value')?.content === resolveColor(paint),
        `${board.name} / ${swatch.name}`, 'Match the swatch label and hex value to its theme variable');
      }
      for (const role of ['success', 'warning']) {
        for (const item of [role, 'on-' + role, role + '-container', 'on-' + role + '-container']) {
          check(roles.has(item), board.name, `Include the shared ${item} state role`);
        }
      }
    }
  }

  function checkMaterialMotion() {
    const preview = readFileSync(new URL('../designs/material3-motion.html', import.meta.url), 'utf8');
    const spec = JSON.parse(preview.match(/<script type="application\/json" id="motion-spec">([\s\S]*?)<\/script>/)[1]);
    const path = '01 公共组件 / Material 3 动效';
    const area = 'component-area-material-motion';
    check(componentsById.has(area), path, 'Include the motion specification in the shared library');
    for (const [key, value] of Object.entries(spec.durations)) {
      const token = design.variables?.[`m3-motion-duration-${key}`];
      check(token?.type === 'number' && token.value === value, path, `Match the preview duration for ${key}`);
    }
    for (const [key, values] of Object.entries(spec.easings)) {
      const token = design.variables?.[`m3-motion-easing-${key}`];
      check(token?.type === 'string' && token.value === `cubic-bezier(${values.join(', ')})`,
        path, `Match the preview easing for ${key}`);
    }
    check(design.variables?.['m3-motion-duration-reduced']?.value === 0,
      path, 'Use immediate updates in reduced motion');
    for (const item of spec.cases) {
      const card = `${area}-${item.id}`;
      const behavior = componentsById.get(card + '-behavior')?.content;
      const reduced = componentsById.get(card + '-reduced')?.content;
      const timing = componentsById.get(card + '-timing')?.content ?? '';
      const [enter, exit] = [item.enter, item.exit].map(([key]) => spec.durations[key]);
      check(nodesById.has(item.source) && behavior === item.description &&
        reduced?.endsWith(item.reduced) && timing.includes(`进入 ${enter} ms`) && timing.includes(`退出 ${exit} ms`),
      `${path} / ${item.title}`, 'Match the preview, source board, and reduced-motion behavior');
    }
    const buttons = [...componentsById.values()].filter(node => node.reusable &&
      ((node.role === 'button' && node.transition) || (/^shared-.*-button(?:-|$)/.test(node.id) &&
        node.children?.some(child => child.type === 'text'))));
    for (const button of buttons) {
      const feedback = button.transition;
      check(feedback?.durationMs === spec.durations['short-2'] && feedback?.easing === 'standard',
        `${path} / ${button.name}`, 'Bind common button feedback to the short standard transition');
    }
  }

  function checkSessionComponents() {
    const page = design.pages.find(page => page.id === 'session-design-page');
    const area = page?.children.find(node => node.id === 'component-area-session-page');
    const checked = new Set();
    function inspectLayers(node, path) {
      if (!node || checked.has(node.id)) return;
      checked.add(node.id);
      const fills = Array.isArray(node.fill) ? node.fill : [node.fill];
      check(node.type !== 'image' && !fills.some(fill => fill?.type === 'image'), path,
        'Build session chrome from editable layers and shared components');
      for (const child of node.children ?? []) inspectLayers(child, `${path} / ${child.name ?? child.id}`);
      if (node.type === 'ref') inspectLayers(nodesById.get(node.ref), `${path} / ${node.ref}`);
      for (const [id, override] of Object.entries(node.descendants ?? {})) {
        const overrideFills = Array.isArray(override.fill) ? override.fill : [override.fill];
        check(!overrideFills.some(fill => fill?.type === 'image'), `${path} / ${id}`,
          'Keep editable fills when overriding session chrome');
      }
    }
    for (const [id, [width, height]] of sessionComponents) {
      const master = area && findDescendant(area, node => node.id === id);
      const path = `08 会话收发与恢复 / 会话 · 页面组件 / ${master?.name ?? id}`;
      check(master?.type === 'frame' && master.reusable && master.width === width && master.height === height,
        path, `Keep the shared session component at ${width} × ${height}`);
      inspectLayers(master, path);
    }
  }

  function checkStatusSurfaces(page) {
    const accented = new Set(['warning-container', 'error-container', 'success-container', 'tertiary-container']);
    for (const board of page.children) {
      if (board.type !== 'frame' || board.id.startsWith('component-area-') ||
          !(board.width >= 360 && board.height >= 600)) continue;
      const path = `${page.name} / ${board.name}`;
      check(!Array.isArray(board.fill) || !board.fill.some(paint => paint.type === 'image'), path,
        'Use editable UI layers for full-page backgrounds');
      const role = solidRole(board)?.role;
      check(!accented.has(role), path,
        'Use a neutral page surface and keep state or accent colors on the relevant elements');
    }
  }

  function checkContrast(node, inheritedBackground, siblingBackgrounds, path) {
    if (node.visible === false || node.opacity === 0) return;
    const isIcon = sharedActionIcon(node);
    const isPaint = node.type === 'text' || isIcon;
    const siblingBackground = siblingBackgrounds.map(solidRole).find(Boolean);
    if (isPaint) {
      const paintNode = isIcon ? actionIconVector(node) : node;
      const foreground = paintNode?.fill?.find(paint => paint?.type === 'solid')?.color;
      const foregroundRole = colorRole(foreground);
      const background = siblingBackground ?? inheritedBackground;
      if (foregroundRole && background) {
        const ratio = contrastRatio(foreground, `$m3-${background.role}-${background.mode}`);
        const threshold = node.type === 'text' ? 4.5 : 3;
        check(ratio === null || ratio >= threshold, path,
          `Keep text and icon contrast at least ${threshold}:1, found ${ratio?.toFixed(2) ?? 'unknown'}:1`);
      }
      return;
    }

    const children = node.children ?? [];
    const iconOptions = children.length > 0 && children.every(sharedActionIcon);
    const surface = children.at(-1);
    const overlayBackground = overlaySurfaces.has(surface?.ref) && surface.ref !== scrimId && solidRole(surface);
    const ownBackground = solidRole(node) ?? (overlayBackground || null) ?? (iconOptions ? siblingBackground : null) ?? inheritedBackground;
    for (const child of children) {
      const siblings = children.filter(sibling => sibling !== child && solidRole(sibling) && containsBox(sibling, child));
      checkContrast(child, ownBackground, siblings, `${path} / ${child.name ?? child.id}`);
    }
  }

  if (!status?.reusable || !back?.reusable || !wideStatus?.reusable) {
    throw new Error('Missing shared mobile status bar or back bar in 01 公共组件');
  }

  const levels = status.children.find(node => node.id === 'auth-phone-status-levels');
  const time = status.children.find(node => node.id === 'auth-phone-status-0');
  const title = back.children.find(node => node.id === 'auth-back-0');
  const button = back.children.find(node => node.id === 'auth-back-1');
  const glyph = button?.children.find(node => node.id === 'auth-back-icon');
  if (!levels || !time || !title || !button || !glyph) {
    throw new Error('Missing time, system icons, title, or back button in the shared mobile bars');
  }

  check(time.x === 24, status.name, 'System time should start at the 24 px inset');
  check(levels.x + levels.width === status.width - 20, status.name, 'System icons should end at the 20 px inset');
  check(iconCenter(levels) === status.height / 2, status.name, 'System icon group must be vertically centered');

  const iconOrder = ['auth-phone-status-cellular', 'auth-phone-status-wifi', 'auth-phone-status-battery'];
  check(levels.children.map(node => node.id).join() === iconOrder.join(),
    status.name, 'Use one group with cellular, Wi-Fi, and battery in that order');
  for (const [index, icon] of levels.children.entries()) {
    check(icon.x >= 0 && icon.x + icon.width <= levels.width &&
      icon.y >= 0 && icon.y + icon.height <= levels.height,
    status.name, `${icon.name} is outside the system icon group`);
    check(Math.abs(iconCenter(icon) - levels.height / 2) <= 1,
      status.name, `${icon.name} is more than 1 px off the shared centerline`);
    if (index === 0) continue;
    const previous = levels.children[index - 1];
    const gap = icon.x - previous.x - previous.width;
    check(Math.abs(gap - 7) <= 0.25, status.name, `Expected about 7 px between ${previous.name} and ${icon.name}, found ${gap.toFixed(2)}`);
  }

  check(button.width === 48 && button.height === 48 && button.y === 0,
    back.name, 'Back button needs a 48 × 48 px touch target aligned to the bar');
  const backIcon = glyph.children?.find(node => node.ref === 'material-icon-arrow-back-rounded');
  const menuIcon = glyph.children?.find(node => node.ref === 'material-icon-menu-rounded');
  check(glyph.width === 22 && glyph.height === 22 && centered(glyph, button) &&
    backIcon?.visible === true && menuIcon?.visible === false &&
    [backIcon, menuIcon].every(node => node.x === 0 && node.y === 0 && node.width === 22 && node.height === 22),
  back.name, 'Use centered 22 px Material back and menu icons inside the touch target');
  check(title.x - (button.x + button.width) === 4 && title.y === 11 && title.fontSize === 18,
    back.name, 'Use the title slot, with 4 px after the touch target and an 18 px title');

  const wideRef = wideStatus.children.find(node => node.ref === statusId);
  check(wideRef?.x === 0 && wideRef?.y === (wideStatus.height - status.height) / 2 &&
    wideRef?.descendants?.[levels.id]?.x + levels.width === wideStatus.width - 20,
  wideStatus.name, 'The wide status bar must retain the same trailing inset and centerline');

  const windowControls = componentsById.get(windowControlsId);
  if (!windowControls?.reusable) throw new Error('Missing shared window controls in 01 公共组件');

  const windowButtons = ['最小化', '最大化', '关闭窗口'];
  const windowGlyphs = new Map();
  check(windowControls.width === 120 && windowControls.height === 36 &&
    windowControls.children.map(node => node.name).join() === windowButtons.join(),
  windowControls.name, 'Use one row of minimize, maximize, and close buttons');

  for (const [index, control] of windowControls.children.entries()) {
    const [icon] = control.children ?? [];
    check(control.x === index * 40 && control.y === 0 && control.width === 40 &&
      control.height === windowControls.height && control.role === 'icon-button',
    windowControls.name, `${control.name}: keep three equally spaced 40 px button slots`);
    check(control.children?.length === 1 && icon && centered(icon, control),
      windowControls.name, `${control.name}: center the visible glyph in its button`);
    if (!icon) continue;
    windowGlyphs.set(icon.id, icon);
    if (index === 0) {
      check(icon.type === 'rectangle' && icon.width === 10 && icon.height === 1.5 &&
        icon.fill?.length > 0 && !icon.stroke,
      windowControls.name, 'Minimize should use a filled 10 × 1.5 px horizontal bar');
    } else {
      check(icon.width === 10 && icon.height === 10, windowControls.name,
        `${control.name}: use the shared 10 × 10 px glyph size`);
    }
  }

  function checkDesktopHeader(id) {
    const bar = nodesById.get(id);
    if (!bar) return;

    const children = new Map(bar.children.map(node => [node.id, node]));
    const menu = bar.children.filter(node => node.id.startsWith(`${bar.id}-home-0-menu`));
    const element = suffix => children.get(`${bar.id}-chrome0-${suffix}`);
    const field = element('field');
    const toggle = element('nav');
    const icon = element('search');
    const hint = element('placeholder');
    if (!menu.length && !field) return;
    const center = bar.height / 2;
    check(menu.length === 5 && menu.every((item, index) => item.x === menu[0].x + index * 46),
      bar.name, 'Keep five evenly spaced desktop menu labels');
    for (const label of [...menu, hint].filter(Boolean)) {
      const path = `${bar.name} / ${label.name}`;
      check(label.textGrowth === 'fixed-width' && typeof label.content === 'string' &&
        label.width >= label.fontSize * [...label.content].length, path,
      'Use a text box wide enough to render the full label in the browser preview');
      checkTextCenter(label, center, path);
    }
    check(toggle && iconCenter(toggle) === center && menu[0]?.x >= toggle.x + toggle.width + 8,
      bar.name, 'Center the navigation toggle and leave space before the menu');
    check(field && field.x + field.width / 2 === bar.width / 2 && iconCenter(field) === center,
      bar.name, 'Center the search field in the window bar');
    if (!field) return;

    check(icon && iconCenter(icon) === center && icon.x - field.x === 13 &&
      hint?.x === icon.x + icon.width + 8,
    bar.name, 'Center the search icon, with a 13 px inset and an 8 px gap before the hint');
    const caps = [element('shortcutcap0'), element('shortcutcap1')];
    const [first, last] = caps;
    check(first && last && first.height === last.height && caps.every(cap => iconCenter(cap) === center) &&
      last.x - (first.x + first.width) === 3 && field.x + field.width - (last.x + last.width) === 13,
    bar.name, 'Align both shortcut keycaps on the centerline with a 3 px gap and a 13 px trailing inset');
    check(hint && first && first.x - (hint.x + hint.width) >= 8,
      bar.name, 'Keep at least 8 px between the search text box and the first keycap');
    for (const [index, cap] of caps.entries()) {
      if (!cap) continue;
      const label = element(`shortcut${index}`);
      check(label?.x - cap.x === (index === 0 ? 5 : 6), bar.name, `${cap.name}: center the label horizontally`);
      check(label?.fontSize === 12, `${bar.name} / ${cap.name}`, 'Use the shared 12 px shortcut label size');
      checkTextCenter(label, iconCenter(cap), `${bar.name} / ${cap.name}`);
    }
  }

  const navigationIcons = new Set();
  const navigationLabels = new Set();
  const navigationRowFrames = new Set();

  function checkNavigationIcon(icon, centerX, centerY, path) {
    check(icon?.type === 'path' && icon.d && solidRole(icon) && !icon.stroke &&
      Math.abs(icon.x + icon.width / 2 - centerX) <= 0.5 && Math.abs(iconCenter(icon) - centerY) <= 0.5,
    path, 'Center the Material glyph on the shared navigation grid');
  }

  function checkSidebars() {
    const variants = [expandedNavigationId, compactNavigationId, drawerNavigationId];
    const [expanded, compact, drawer] = variants.map(id => componentsById.get(id));
    check(expanded?.reusable && compact?.reusable && drawer?.reusable && compact.width === 64,
      '工作区侧栏', 'Use the shared expanded, compact and drawer navigation components');
    if (!expanded || !compact || !drawer) return;

    const logo = expanded.children.find(child => child.type === 'frame' && child.reusable);
    const glyphs = new Map();
    for (const id of variants) {
      const variant = componentsById.get(id);
      const spec = navigationGrids.get(id);
      const brand = variant.children.find(child => child === logo || child.ref === logo?.id);
      check(logo?.width === 27 && logo.height === 27 && brand?.x + logo.width / 2 === spec.iconX &&
        brand?.y + logo.height / 2 === spec.brandY, variant.name, 'Align the brand mark with the icon column');
      const rows = navigationRows(variant);
      check(rows.length > 0, variant.name, 'Include the navigation destinations');
      const destinations = new Set();
      for (const [index, { icon, label, frame }] of rows.entries()) {
        if (frame) navigationRowFrames.add(frame.id);
        const destination = label?.content ?? icon?.name;
        const path = `${variant.name} / ${destination ?? frame?.name}`;
        const center = spec.firstY + index * spec.pitch - (frame?.y ?? 0);
        checkNavigationIcon(icon, spec.iconX - (frame?.x ?? 0), center, path);
        if (icon) {
          navigationIcons.add(icon.id);
          const first = glyphs.get(destination);
          if (variant === expanded) glyphs.set(destination, icon);
          else check(first && first.d === icon.d && first.width === icon.width && first.height === icon.height,
            path, 'Use the same glyph for the destination in each navigation variant');
        }
        check(destination && !destinations.has(destination), path, 'Use one row per navigation destination');
        destinations.add(destination);
        if (!spec.labelWidth) continue;
        if (label) navigationLabels.add(label.id);
        check(label?.x + (frame?.x ?? 0) === spec.labelX && label?.y === center - 10 &&
          label?.width === spec.labelWidth && label?.textGrowth === 'fixed-width', path,
        'Align the navigation label column and text baseline');
        checkTextCenter(label, center, path);
      }
      check([...destinations].join('\n') === [...glyphs.keys()].join('\n'), variant.name,
        'Include the same destinations in the same order in each navigation variant');
    }

    const categories = nodesById.get(categoryNavigationId);
    const categoryGrid = navigationGrids.get(categoryNavigationId);
    if (categories) {
      const rows = navigationRows(categories);
      check(rows.length === categories.children.length, categories.name, 'Use a row for each settings category');
      for (const [index, { frame, icon, label }] of rows.entries()) {
        if (frame) navigationRowFrames.add(frame.id);
        if (icon) navigationIcons.add(icon.id);
        if (label) navigationLabels.add(label.id);
        const path = `${categories.name} / ${frame?.name ?? label?.name}`;
        check(frame?.x === 0 && frame.y === index * categoryGrid.pitch && frame.height === 40 && frame.width === categories.width &&
          label?.x === categoryGrid.labelX && label.y === categoryGrid.firstY - 10, path, 'Align the icon and label on the shared category grid');
        checkNavigationIcon(icon, categoryGrid.iconX, categoryGrid.firstY, path);
        checkTextCenter(label, categoryGrid.firstY, path);
      }
    }
  }

  function checkDeviceHeaders() {
    const compact = nodesById.get('auth-compact-window');
    const row = compact?.children.find(node => node.ref === windowControlsId);
    if (row) checkTextCenter(compact.children.find(node => node.id === 'auth-compact-window-3'),
      row.y + windowControls.height / 2, compact.name);

    for (const id of ['auth-wide-head', 'auth-tabs']) {
      const bar = nodesById.get(id);
      if (!bar) continue;
      const part = index => bar.children.find(node => node.id === `${id}-${index}`);
      const [indicator, divider, pending, granted, qr, qrBox, heading] = [0, 1, 2, 3, 4, 5, 6].map(part);
      check(indicator && divider && pending && granted && pending.y === granted.y && pending.fontSize === granted.fontSize &&
        indicator.x === pending.x && indicator.y + indicator.height === divider.y + divider.height,
      bar.name, 'Align the tab labels and attach the indicator to the divider');
      if (qrBox) {
        checkTextCenter(qr, iconCenter(qrBox), `${bar.name} / 二维码按钮`);
        checkTextCenter(heading, iconCenter(qrBox), `${bar.name} / 页面标题`);
      }
    }
  }

  function findDescendant(node, predicate) {
    if (!node || typeof node !== 'object') return null;
    if (predicate(node)) return node;
    for (const child of node.children ?? []) {
      const match = findDescendant(child, predicate);
      if (match) return match;
    }
    return null;
  }

  function checkMessageImagePreview() {
    const thumbnailIds = ['inline-media-draft-card-0', 'inline-media-sent-card-0',
      'inline-touch-base-9', 'inline-desktop-9'];
    const src = nodesById.get('inline-media-sent-card-0')?.src;
    for (const id of thumbnailIds) {
      const thumbnail = nodesById.get(id);
      check(src?.startsWith('op-image:') && thumbnail?.type === 'image' && thumbnail.src === src,
        id, 'Use the same embedded screenshot throughout the message states');
    }
    for (const variant of ['dl', 'dd', 'ml', 'md']) {
      const id = `supp-session-image-fullscreen-${variant}`;
      const board = nodesById.get(id);
      const image = findDescendant(board, node => node.type === 'image');
      const path = board?.name ?? id;
      check(image?.src === src && board?.children.some(child => child.ref === 'message-image-backdrops'),
        path, 'Open the original image that the message thumbnail displays');
    }
  }

  function localBox(node) {
    return { name: node.name, x: node.x ?? 0, y: node.y ?? 0, width: node.width, height: node.height };
  }

  function fillsFrame(layer, frame) {
    return layer && (layer.x ?? 0) === 0 && (layer.y ?? 0) === 0 &&
      layer.width === frame.width && layer.height === frame.height;
  }

  function checkOverlays({ node, instance }, children, path, isSample) {
    const kind = node.sourceId ?? node.id;
    if (overlaySurfaces.has(kind)) {
      const paint = children.find(child => child.id === `${kind}-paint`);
      const color = solidRole(paint);
      check(fillsFrame(paint, node) && color &&
        (instance?.width ?? node.width) === node.width && (instance?.height ?? node.height) === node.height,
        path, 'Size the common overlay surface to its instance and use a theme color');
      if (kind === sheetSurfaceId) {
        const handle = children.find(child => child.id === `${kind}-handle`);
        check(handle && handle.x + handle.width / 2 === node.width / 2,
          path, 'Center the shared drag handle in the bottom sheet');
      }
      if (kind === floatingSurfaceId && color?.mode === 'dark') {
        check(!['surface-container', 'surface-container-high'].includes(color.role),
          path, 'Use a distinct elevated surface for dark anchored panels');
      }
      if (kind === scrimId) check(color?.role === 'scrim', path, 'Use the shared scrim color');
    }

    const surfaces = children.filter(child => panelSurfaces.has(child.sourceId));
    for (const surface of surfaces) {
      check(children.at(-1) === surface, path, 'Place the shared surface behind the overlay content');
      if (!isSample || !solidRole(node)) {
        check(surfaces.length === 1 && fillsFrame(surface, node) && !node.fill?.length,
          path, 'Use one shared surface that fills the overlay container');
      }
    }

    const scrim = children.find(child => child.sourceId === scrimId);
    if (!scrim) return;
    const panels = children.filter(child => visibleLayers(child.view, nodesById)
      .some(({ node }) => panelSurfaces.has(node.sourceId)));
    if (!panels.length) return;
    const scrimIndex = children.indexOf(scrim);
    for (const panel of panels) {
      check(children.indexOf(panel) < scrimIndex && containsBox(localBox(scrim), localBox(panel)),
        path, 'Place the overlay in front of the shared scrim and inside its bounds');
    }
    check(scrimIndex < children.length - 1, path, 'Place the scrim over the background content');
    check((!Number.isFinite(node.width) || (scrim.x === 0 && scrim.width === node.width)) &&
      (!Number.isFinite(node.height) || (scrim.y >= 0 && scrim.y + scrim.height === node.height)),
    path, 'Cover the overlay area from edge to edge with the shared scrim');
  }

  function checkMenuLayout(node, children, path) {
    if ((node.sourceId ?? node.id) === popupTriggerId) {
      const arrow = children.find(child => child.id === `${popupTriggerId}-arrow`);
      const label = children.find(child => child.id === `${popupTriggerId}-label`);
      const paint = children.find(child => child.id === `${popupTriggerId}-paint`);
      check(arrow && label?.x === 11 && iconCenter(arrow) === node.height / 2 &&
        label.x + label.width <= arrow.x - 8 && arrow.x + arrow.width <= node.width - 8 && fillsFrame(paint, node),
      path, 'Align the menu arrow and leave room between the label, arrow and edge');
    }

    const surface = children.find(child => child.sourceId === menuSurfaceId);
    if (!surface) return;
    const options = children.filter(child => child.sourceId === popupItemId);
    if (fillsFrame(surface, node)) {
      check(options.length > 0 && options.length === children.length - 1,
        path, 'Use the shared option rows on the menu surface');
    }
    if (!options.length) return;
    const selected = options.filter(option => visibleLayers(option.view, nodesById)
      .some(({ node }) => node.id === `${popupItemId}-check`));
    check(selected.length === 1, path, 'Show one selected option in the single-choice menu');
    for (const option of options) {
      check(containsBox(localBox(surface), localBox(option)), path, `${option.name} must fit on the menu surface`);
    }
    checkFrameOverlaps(options.map(localBox).filter(hasBox), path);
  }

  function checkComposerLayout(node, children, path) {
    const kind = node.sourceId ?? node.id;
    if (kind === composerFieldId) {
      const surface = children.find(child => child.id === `${composerFieldId}-surface`);
      const send = children.find(child => child.id === `${composerFieldId}-send-slot`);
      check(fillsFrame(surface, node), path, 'Match the reusable input surface to the instance size');
      if (send) {
        check(send.x + send.width === node.width - 14 && send.y === Math.round((node.height - send.height) / 2) &&
          visibleLayers(send.view, nodesById).some(({ node }) => node.sourceId === 'session-composer-send'),
        path, 'Center the shared send button with a 14 px trailing inset');
      }
    }
    if (kind !== homeComposerId) return;

    const field = children.find(child => child.sourceId === composerFieldId);
    const inputLayers = field ? visibleLayers(field.view, nodesById).map(({ node }) => node) : [];
    const hint = inputLayers.find(child => child.id === `${composerFieldId}-hint`);
    check(fillsFrame(field, node) && hint?.x === 18 && hint.width === node.width - 36,
      path, 'Fill the composer with the shared input field and give the text equal 18 px insets');
    const inputMode = solidRole(inputLayers.find(child => child.id === `${composerFieldId}-surface`))?.mode;
    for (const selector of children.filter(child => (child.sourceId ?? '').startsWith('shared-composer-selector-'))) {
      const surface = visibleLayers(selector.view, nodesById).find(({ node }) => fillsFrame(node, selector));
      check(inputMode && solidRole(surface?.node)?.mode === inputMode,
        path, `Use the same theme for ${selector.name} and the composer input`);
    }
    const mic = children.find(child => child.sourceId === 'shared-message-composer-controls-941511ee');
    const send = children.find(child => child.sourceId === 'session-composer-send');
    check(Number(Boolean(mic)) + Number(Boolean(send)) === 1, path, 'Show one of the microphone and send actions');
    check(children.some(child => child.sourceId === 'shared-message-composer-controls-37dd37ec'),
      path, 'Include the shared attachment action');
    const actions = children.filter(child => child !== field).sort((a, b) => a.x - b.x);
    let right = 0;
    for (const action of actions) {
      check(action.x >= right + 4 && iconCenter(action) === node.height - 30,
        path, `Align and space ${action.name} on the composer action row`);
      right = action.x + action.width;
    }
    check(right <= node.width - 12, path, 'Keep a 12 px trailing inset after the composer actions');
  }

  function checkComposerContainer(node, children, path, isSample) {
    const composers = children.filter(child => child.sourceId === homeComposerId);
    if (!composers.length) return;
    const [composer] = composers;
    const isSidebar = child => [expandedNavigationId, compactNavigationId].includes(child.sourceId);
    const sidebar = children.find(child => isSidebar(child) ||
      visibleLayers(child.view, nodesById).some(({ node }) => isSidebar(node)));
    const viewports = children.filter(child => child.clipContent && child.width >= composer.width && !isSidebar(child));
    if (Number.isFinite(node.width)) {
      const contentLeft = sidebar ? (sidebar.x ?? 0) + sidebar.width : 0;
      const centerX = viewports.length === 1 ? viewports[0].x + viewports[0].width / 2 :
        sidebar ? null : node.width / 2;
      check(composers.length === 1 && composer.x >= contentLeft && composer.x + composer.width <= node.width &&
        (centerX === null || Math.abs(composer.x + composer.width / 2 - centerX) <= 0.5),
      path, 'Align one workspace composer within the content edges');
    }
    if (!isSample && Number.isFinite(node.height)) {
      const bottomInset = node.height - composer.y - composer.height;
      check(sidebar ? bottomInset === 14 : bottomInset >= 16,
        path, 'Reserve the bottom inset below the workspace composer');
    }
    for (const viewport of viewports.filter(child => child.x < composer.x + composer.width &&
      child.x + child.width > composer.x)) {
      check(viewport.y + viewport.height <= composer.y, path, 'Keep the scroll viewport above the composer');
    }
    for (const attachment of children.filter(child => child.role === 'card')) {
      const contents = visibleLayers(attachment.view, nodesById);
      const thumbnail = contents.find(child => child.node.type === 'frame' &&
        visibleLayers(child, nodesById).some(({ node }) => node.type === 'image'));
      if (!thumbnail) continue;
      const image = visibleLayers(thumbnail, nodesById).find(({ node }) => node.type === 'image').node;
      const remove = contents.find(({ node }) => node.role === 'icon-button');
      const gap = design.variables?.['m3-space-3']?.value ?? 12;
      check(attachment.x === composer.x,
        path, 'Align the draft attachment to the leading edge above the composer');
      check(attachment.y + attachment.height + gap <= composer.y,
        path, `Leave at least ${gap} px between the draft attachment and composer`);
      check(viewports.every(viewport => viewport.y + viewport.height + gap <= attachment.y),
        path, `Leave at least ${gap} px between the scroll viewport and draft attachment`);
      check(thumbnail.node.clipContent && image.src?.startsWith('op-image:') && centered(image, thumbnail.node),
        path, 'Center the embedded image in its clipped draft thumbnail');
      const glyph = remove && visibleLayers(remove, nodesById);
      check(remove?.node.y === 0 && remove.node.x + remove.node.width === attachment.width &&
        glyph.length === 1 && centered(glyph[0].node, remove.node),
      path, 'Align the attachment removal action to the top trailing corner');
    }
  }

  function checkControlRows(node, children, path) {
    const icons = children.filter(child => (child.sourceId ?? '').startsWith('material-icon-'));
    const controls = children.filter(child => /^(session-composer-|shared-(composer-selector|message-composer-controls)-)/
      .test(child.sourceId ?? ''));
    const field = children.some(child => child.sourceId === composerFieldId);
    const buttons = children.filter(child => ['button', 'icon-button'].includes(child.role));
    const call = buttons.find(child => child.sourceId === 'n17386');
    const filter = buttons.find(child => child.sourceId === 'home-filter-action');
    const add = icons.filter(child => child.sourceId === 'material-icon-add-rounded');
    let row;
    if (node.role === 'toolbar') row = [...new Set([...buttons, ...icons])];
    else if (field && (node.sourceId ?? node.id) !== homeComposerId) row = controls;
    else if (filter && add.length === 1) {
      row = [filter, add[0]];
      check(filter.x + filter.width <= add[0].x - 8, path, 'Leave space between the filter and add actions');
    } else if (call && icons.length === 2 && children.filter(child => child.type === 'text').length === 1) {
      row = [...icons, call];
    }
    if (!row || row.length < 2) return;
    check(row.every(action => Math.abs(iconCenter(action) - iconCenter(row[0])) <= 0.5),
      path, 'Align the controls to one action centerline');
    if (node.role === 'toolbar') checkFrameOverlaps(row.map(localBox).filter(hasBox), path);
  }

  function checkComposerSelector(node, children, path) {
    if (!(node.sourceId ?? node.id).startsWith('shared-composer-selector-')) return;
    const label = children.find(child => child.type === 'text');
    const foreground = label?.fill?.find(paint => paint.type === 'solid')?.color;
    const surface = children.find(child => child.type !== 'text' && fillsFrame(child, node));
    const background = surface?.fill?.find(paint => paint.type === 'solid')?.color;
    check(colorRole(foreground)?.mode === colorRole(background)?.mode && contrastRatio(foreground, background) >= 4.5,
      path, 'Keep the selector label readable on its themed input surface');
  }

  function checkImageViewer(children, path) {
    const toolbar = children.find(child => child.sourceId === 'message-image-backdrops');
    const stage = toolbar && children.find(child => child.type === 'frame' && child !== toolbar &&
      visibleLayers(child.view, nodesById).some(({ node }) => node.type === 'image'));
    if (!stage) return;
    const image = visibleLayers(stage.view, nodesById).find(({ node }) => node.type === 'image').node;
    check(image.objectFit === 'fit' && centered(image, stage) &&
      image.width <= stage.width - 32 && image.height <= stage.height - 32,
    path, 'Center the full image inside the preview with 16 px minimum insets');
    check(toolbar.y + toolbar.height + 16 <= stage.y,
      path, 'Leave 16 px between the background controls and preview stage');
  }

  function checkSettingsRows(node, children, path) {
    const switches = children.filter(child => /^shared-switch-/.test(child.sourceId ?? ''));
    if (!switches.length || !Number.isFinite(node.width)) return;
    const dividers = children.filter(child => child.role === 'separator' ||
      (child.type === 'rectangle' && child.name === '分隔线'));
    if (!dividers.length) return;
    for (const divider of dividers) {
      check(divider.x === 0 && divider.width === node.width, path, `${divider.name} must span the content width`);
    }
    const chevrons = children.filter(child => /^material-icon-(chevron-right|keyboard-arrow-down|edit)-/.test(child.sourceId ?? ''));
    for (const control of [...switches, ...chevrons]) {
      check(control.x + control.width === node.width, path, `${control.name} must align to the trailing content edge`);
    }
    for (const icon of chevrons) {
      const trailingValue = children.find(child => child.type === 'text' && child.x > node.width / 2 &&
        Math.abs(child.y + child.fontSize * 0.75 - iconCenter(icon)) <= 3);
      if (trailingValue) {
        check(trailingValue.x + trailingValue.width <= icon.x - 7,
          path, `${trailingValue.name} needs space before ${icon.name}`);
      }
    }
  }

  function checkBarLayout(node, children, path) {
    const systems = children.filter(child => child.role === 'status-bar' || systemRefs.has(child.sourceId));
    const headers = children.filter(child => child.sourceId === backId);
    check(systems.length <= 1 && headers.length <= 1, path, 'Found duplicate status or back bars');
    const [system] = systems;
    const [header] = headers;
    if ((system || header) && node.role !== 'status-bar') {
      check(!children.some(child => !systemRefs.has(child.sourceId ?? child.id) &&
        (child.role === 'status-bar' || ['Status Bar', '系统状态'].includes(child.name) ||
        (child.content === '9:41' && child.y < 62))), path, 'Use the shared status bar instead of copied time or status icons');
    }
    if (system && header) {
      check((header.x ?? 0) === (system.x ?? 0) && (header.y ?? 0) === (system.y ?? 0) + system.height,
        path, 'Back bar must align to the status bar and start immediately below it');
      for (const action of children.filter(child => child.role === 'icon-button' && child.y === header.y)) {
        check(action.width >= 48 && action.height === header.height &&
          action.x >= (header.x ?? 0) + title.x + title.width + 8 && action.x + action.width <= node.width,
        path, `${action.name}: reserve a 48 px target and at least 8 px after the title slot`);
        const glyphs = visibleLayers(action.view, nodesById);
        check(glyphs.length === 1 && centered(glyphs[0].node, action),
          path, `${action.name}: center the glyph inside its touch target`);
      }
    }

    const bar = children.find(child => windowBarIds.has(child.sourceId));
    if (bar && !node.clipContent && Number.isFinite(node.width) && Number.isFinite(node.height)) {
      const bounds = { x: 0, y: 0, width: node.width, height: node.height };
      for (const child of children) {
        // A smaller instance slot can retain the master's larger rendered bounds.
        const master = nodesById.get(child.sourceId);
        const root = child.view.overrides[child.sourceId];
        const box = {
          ...localBox(child),
          width: Math.max(child.width ?? 0, root?.width ?? master?.width ?? 0),
          height: Math.max(child.height ?? 0, root?.height ?? master?.height ?? 0),
        };
        if (hasBox(box)) check(containsBox(bounds, box), path,
          `${child.name} extends beyond the desktop window; size the component root or clip the window`);
      }
    }
    const rail = children.find(child => child.sourceId === compactNavigationId);
    if (bar && rail) {
      check((rail.x ?? 0) === (bar.x ?? 0) && rail.y === (bar.y ?? 0) + bar.height,
        path, 'Place the compact navigation rail under the window bar');
    }

    const rows = children.filter(child => child.sourceId === windowControlsId);
    if (!rows.length) return;
    const [row] = rows;
    check(rows.length === 1 && row.x + row.width === node.width &&
      row.y === Math.round((node.height - row.height) / 2), path,
    'Use a single shared window control row aligned right and centered on a full pixel');
    check(!children.some(child => windowButtons.includes(child.name)), path,
      'Place window buttons through the shared control row');
  }

  function checkResolvedLayout(view, children, path, offsets, isSample) {
    const { node } = view;
    if (node.type !== 'frame') return;
    const layers = children.map((view, index) => ({ ...view.node, ...offsets[index], view }));
    if (node.layout && node.layout !== 'none') {
      if (node.role === 'toolbar' && offsets.length === children.length) checkControlRows(node, layers, path);
      return;
    }
    checkOverlays(view, layers, path, isSample);
    checkMenuLayout(node, layers, path);
    checkComposerLayout(node, layers, path);
    checkComposerContainer(node, layers, path, isSample);
    checkComposerSelector(node, layers, path);
    checkControlRows(node, layers, path);
    checkImageViewer(layers, path);
    checkSettingsRows(node, layers, path);
    checkBarLayout(node, layers, path);
  }

  const geometryKeys = ['x', 'y', 'width', 'height', 'rotation', 'd', 'fontSize', 'lineHeight'];
  const windowGeometryKeys = [...geometryKeys, 'fontFamily', 'fontWeight', 'letterSpacing', 'textAlign', 'textGrowth'];
  const systemRefs = new Set([statusId, wideStatusId]);
  let checkedInstances = 0;
  let checkedWindowBars = 0;
  let checkedColors = 0;
  let checkedComponentRefs = 0;
  let checkedActionIcons = 0;
  let checkedActionRows = 0;

  function checkOverrides(master, overrides, path) {
    for (const [id, patch] of Object.entries(overrides ?? {})) {
      const target = findDescendant(master, node => node.id === id);
      check(target, path, `Component override ${id} must target a layer in ${master.id}`);
      check(!('iconFontName' in patch), path, 'Use the shared vector when changing an action icon');
      if (navigationIcons.has(id)) {
        check(Object.keys(patch).every(key => key === 'fill'), path,
          `Override only the theme color of navigation icon ${target?.name ?? id}`);
        const foreground = patch.fill?.[0]?.color;
        const role = colorRole(foreground);
        const ratio = role && contrastRatio(foreground, `$m3-surface-container-${role.mode}`);
        check(ratio >= 4.5, path, `Keep navigation icon ${target?.name ?? id} readable on the sidebar surface`);
      }
      if (navigationLabels.has(id)) {
        check(Object.keys(patch).every(key => key === 'fill' || key === 'fontWeight'), path,
          `Use the shared layout of navigation label ${target?.name ?? id}`);
      }
      if (navigationRowFrames.has(id)) {
        check(!geometryKeys.some(key => key in patch), path,
          `Align navigation row ${target?.name ?? id} in its shared component`);
      }
      if (target?.type === 'text' && patch.visible === false) {
        // The browser preview can include wrapped hidden text when computing frame height.
        check(patch.width === undefined && patch.textGrowth === undefined, path,
          `Hide ${target.name} with visibility instead of resizing its text box`);
      }
      if (patch.descendants && target) {
        const nested = nodesById.get(target.ref);
        check(nested?.reusable, path, `Nested override ${id} must target a component instance`);
        if (nested?.reusable) {
          checkOverrides(nested, patch.descendants, path);
          if (sharedActionIcon(target)) checkActionIcon({ ...target, ...patch }, path);
        }
      }
    }
  }

  function checkWindowBar(instance, path) {
    checkedWindowBars++;
    check(instance.x === 0 && instance.y === 0 && instance.width === undefined && instance.height === undefined,
      path, 'Use the master size and keep the shared window bar at the top-left of the frame');
    const controlsId = nodesById.get(instance.ref).children.find(child => child.ref === windowControlsId)?.id;
    const overrides = instance.descendants ?? {};
    check(!Object.keys(overrides).some(id => windowGlyphs.has(id) || id.startsWith(`${windowControlsId}-button-`)),
      path, 'Use the shared window control row for glyph color overrides');
    for (const [id, patch] of Object.entries(overrides)) {
      const geometry = windowGeometryKeys.filter(key => key in patch);
      check(geometry.length === 0, path, `Change ${id} in the shared window bar instead of overriding ${geometry.join(', ')}`);
    }
    const row = overrides[controlsId];
    if (!row) return;
    check(Object.keys(row).every(key => key === 'descendants'), path,
      'Window control row can only override glyph color');
    for (const [id, patch] of Object.entries(row.descendants ?? {})) {
      const icon = windowGlyphs.get(id);
      check(icon && Object.keys(patch).every(key => key === 'fill' || key === 'stroke') &&
        (!patch.stroke || (patch.stroke.thickness === icon.stroke?.thickness && patch.stroke.align === icon.stroke?.align)),
      path, `Window control ${id} may only change its fill or stroke color`);
    }
  }

  function checkPaints(value, path) {
    if (!value || typeof value !== 'object') return;
    if (Array.isArray(value)) {
      for (const child of value) checkPaints(child, path);
      return;
    }
    for (const [key, child] of Object.entries(value)) {
      if (key === 'color') {
        checkedColors++;
        check(typeof child === 'string' && child.startsWith('$') && design.variables?.[child.slice(1)]?.type === 'color',
          path, `Use a defined color variable for ${JSON.stringify(child)}`);
      } else if ((key === 'src' || key === 'url') && typeof child === 'string' && child.startsWith('op-image:')) {
        const id = child.slice('op-image:'.length);
        imageSources.add(id);
        check(/^data:image\/[^;,]+;base64,[A-Za-z0-9+/]/i.test(design.images?.[id] ?? ''),
          path, `Restore the embedded image for ${child}`);
      } else {
        checkPaints(child, path);
      }
    }
  }

  function inspect(node, path, parentId, visibleLibrary = false) {
    check(node.type !== 'icon_font', path, 'Use shared vector icons instead of renderer font glyphs');
    const { children = [], ...properties } = node;
    checkPaints(properties, path);
    visibleLibrary = visibleLibrary && node.visible !== false && node.opacity !== 0;
    if (visibleLibrary && node.type === 'text' && typeof node.content === 'string' && /\p{Script=Han}/u.test(node.content)) {
      // The bundled browser renderer can shrink CJK text when it estimates an auto width.
      check(node.textGrowth !== 'auto' && Number.isFinite(node.width) && node.width > 0,
        path, 'Give visible Chinese labels an explicit text width for the browser preview');
    }
    if (node.type === 'ref') {
      checkedComponentRefs++;
      const master = nodesById.get(node.ref);
      check(master?.reusable, path, `Use an existing component master for ${node.ref}`);
      if (master?.reusable) checkOverrides(master, node.descendants, path);
    }
    if (sharedActionIcon(node)) {
      checkedActionIcons++;
      checkActionIcon(node, path);
    }
    if (node.type === 'ref' && windowBarIds.has(node.ref)) checkWindowBar(node, path);
    if (node.type === 'ref' && (systemRefs.has(node.ref) || node.ref === backId)) {
      checkedInstances++;
      for (const [layerId, overrides] of Object.entries(node.descendants ?? {})) {
        const geometry = geometryKeys.filter(key => key in overrides);
        const wideInset = parentId === wideStatusId && layerId === levels.id && geometry.join() === 'x';
        check(geometry.length === 0 || wideInset, path,
          `Change ${layerId} in the shared component instead of overriding ${geometry.join(', ')}`);
      }
      if (node.ref === backId) {
        const backVisible = node.descendants?.[backIcon?.id]?.visible ?? backIcon?.visible;
        const menuVisible = node.descendants?.[menuIcon?.id]?.visible ?? menuIcon?.visible;
        check(backVisible !== menuVisible, path, 'Show exactly one of the shared back and menu icons');
      }
    }

    for (const child of children) inspect(child, `${path} / ${child.name ?? child.id}`, node.id, visibleLibrary);
  }

  checkSessionComponents();
  checkPaletteSwatches();
  checkMaterialMotion();
  for (const id of windowBarIds) checkDesktopHeader(id);
  checkSidebars();
  checkDeviceHeaders();
  checkMessageImagePreview();

  for (const page of design.pages) {
    checkComponentAreas(page);
    checkStatusSurfaces(page);
    for (const board of page.children) {
      const boardPath = `${page.name} / ${board.name}`;
      inspect(board, boardPath, page.id, board.id.startsWith('component-area-'));
      checkContrast(board, board.type === 'text' || sharedActionIcon(board) ? null : solidRole(board), [], boardPath);
      scanActionAlignment(board, nodesById, (action, issues) => {
        checkedActionRows++;
        for (const issue of issues) check(false, `${page.name} / ${action.path}`, issue);
      }, (view, children, path, offsets) => {
        checkResolvedLayout(view, children, `${page.name} / ${path}`, offsets, board.id.startsWith('component-area-'));
      });
    }
    checkFrameOverlaps(page.children.filter(node => node.type === 'frame' && hasBox(node)), page.name);
  }
  return {
    errors,
    summary: `OpenPencil checks passed for ${checkedComponentRefs} component references, including ${checkedActionIcons} shared action icons, ${checkedActionRows} icon and label rows, ${checkedInstances} mobile bars, ${checkedWindowBars} window bars, ${checkedColors} paint values, and ${imageSources.size} embedded images.`,
  };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const designPath = process.argv[2] ?? new URL('../designs/main.op', import.meta.url);
  const design = JSON.parse(readFileSync(designPath, 'utf8'));
  const { errors, summary } = validateLayout(design);
  if (errors.length) {
    for (const error of errors) console.error(error);
    console.error(`${errors.length} OpenPencil layout issue(s).`);
    process.exitCode = 1;
  } else {
    console.log(summary);
  }
}
