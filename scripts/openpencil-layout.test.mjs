import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { validateLayout } from './check-openpencil-layout.mjs';

const designFile = new URL('../designs/main.op', import.meta.url);

function layer(id, type, props) {
  return { type, id: `layout-test-${id.replaceAll(' ', '-')}`, name: `New ${id}`, ...props };
}

function ref(id, ref, x, y, props) {
  return layer(id, 'ref', { ref, x, y, ...props });
}

function frame(id, x, y, width, height, children, props) {
  return layer(id, 'frame', { x, y, width, height, layout: 'none', children, ...props });
}

test('checks new boards, screen sizes and component overrides without registering their IDs', async () => {
  const fixture = JSON.parse(await readFile(designFile, 'utf8'));
  const status = ref('system', 'auth-phone-status', 0, 0);
  const back = ref('header', 'auth-back', 0, 32);
  const firstAction = ref('first action', 'material-icon-add-rounded', 20, 10);
  const secondAction = ref('second action', 'material-icon-search-rounded', 60, 10);
  const toolbar = frame('toolbar', 16, 96, 200, 44, [firstAction, secondAction], { role: 'toolbar' });
  const trigger = ref('trigger', 'shared-popup-menu-trigger', 16, 156);
  const option = ref('option', 'shared-popup-menu-item', 0, 5);
  const alternate = ref('alternate', 'shared-popup-menu-item', 0, 43, {
    descendants: { 'shared-popup-menu-item-check': { visible: false } },
  });
  const menuSurface = ref('menu background', 'shared-popup-menu-surface', 0, 0);
  const menu = frame('menu', 16, 194, 222, 94, [option, alternate, menuSurface]);
  const input = ref('input', 'shared-message-composer-field', 16, 320);
  const toggle = ref('toggle', 'shared-switch-on-ecf4d454', 256, 0);
  const separator = layer('divider', 'rectangle', { x: 0, y: 34, width: 298, height: 1, role: 'separator' });
  const settings = frame('settings', 16, 410, 298, 48, [toggle, separator]);
  const dialogSurface = ref('dialog background', 'shared-dialog-surface', 0, 0, {
    width: 200, height: 80,
    descendants: {
      'shared-dialog-surface': { width: 200, height: 80 },
      'shared-dialog-surface-paint': { width: 200, height: 80 },
    },
  });
  const dialog = frame('dialog', 16, 16, 200, 80, [dialogSurface]);
  const scrim = ref('scrim', 'shared-overlay-scrim', 0, 0);
  const background = frame('content', 0, 0, 256, 140, []);
  const overlay = frame('overlay', 16, 490, 256, 140, [dialog, scrim, background]);
  const board = frame('screen', 0, 0, 411, 760, [status, back, toolbar, trigger, menu, input, settings, overlay]);
  fixture.pages.push({ id: 'layout-test-page', name: 'New layouts', children: [board] });

  assert.deepEqual(validateLayout(fixture).errors, []);

  back.y += 5;
  secondAction.x = firstAction.x + 5;
  secondAction.y += 7;
  trigger.descendants = { 'shared-popup-menu-trigger-arrow': { y: 20 } };
  alternate.descendants['shared-popup-menu-item-check'].visible = true;
  alternate.y = option.y + 20;
  input.descendants = { 'shared-message-composer-field-surface': { width: 300 } };
  separator.width -= 10;
  overlay.children = [scrim, dialog, background];
  const output = validateLayout(fixture).errors.join('\n');
  for (const issue of [
    'Back bar must align to the status bar',
    'Align the controls to one action centerline',
    'New first action overlaps New second action',
    'Align the menu arrow',
    'Show one selected option',
    'New option overlaps New alternate',
    'Match the reusable input surface to the instance size',
    'New divider must span the content width',
    'Place the overlay in front of the shared scrim',
  ]) assert.ok(output.includes(issue), `Missing ${issue}\n${output}`);
});

test('checks master bounds in a resized desktop window', async () => {
  const fixture = JSON.parse(await readFile(designFile, 'utf8'));
  const bar = ref('window bar', 'workspace-window-bar', 0, 0);
  const surface = ref('content surface', 'workspace-desktop-content-surface', 208, 40, {
    width: 1072, height: 580,
    descendants: { 'workspace-desktop-content-surface-fill': { width: 1072, height: 580 } },
  });
  const board = frame('short desktop', 0, 0, 1280, 620, [bar, surface]);
  fixture.pages.push({ id: 'layout-test-window-page', name: 'New windows', children: [board] });

  assert.match(validateLayout(fixture).errors.join('\n'), /New content surface extends beyond the desktop window/);

  surface.descendants[surface.ref] = { width: 1072, height: 580 };
  assert.deepEqual(validateLayout(fixture).errors, []);

  delete surface.descendants[surface.ref];
  board.clipContent = true;
  assert.deepEqual(validateLayout(fixture).errors, []);
});
