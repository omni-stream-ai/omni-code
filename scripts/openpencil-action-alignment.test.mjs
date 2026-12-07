import assert from 'node:assert/strict';
import { test } from 'node:test';
import { scanActionAlignment } from './openpencil-action-alignment.mjs';

const iconMaster = { id: 'material-icon-add-rounded', type: 'frame', width: 20, height: 20 };
const icons = new Map([[iconMaster.id, iconMaster]]);

function action({ labelY = 11.5, alignItems = 'center', auto = false, role } = {}) {
  return {
    id: 'new-action', type: 'frame', name: '新的操作', width: 100, height: 44, role,
    layout: auto ? 'horizontal' : 'none',
    alignItems,
    gap: 6,
    children: [
      { id: 'glyph', type: 'ref', ref: iconMaster.id, x: 12, y: 12 },
      { id: 'label', type: 'text', content: '新增', x: 38, y: labelY, width: 34, fontSize: 14 },
    ],
  };
}

function scan(board, index = icons) {
  const results = [];
  scanActionAlignment(board, index, (row, issues, sample) => {
    results.push({ id: row.node.id, issues, sample });
  });
  return results;
}

test('checks a new compact group without requiring a button or board ID', () => {
  const [result] = scan(action({ labelY: 16 }));
  assert.equal(result.id, 'new-action');
  assert.match(result.issues[0], /estimated vertical offset 4.5 px/);
});

test('resolves the text baseline and sampling position of a shared instance', () => {
  const master = action();
  const index = new Map([...icons, [master.id, master]]);
  const instance = {
    id: 'new-instance', type: 'ref', ref: master.id, x: 120, y: 80,
    descendants: { label: { y: 16 } },
  };
  const [result] = scan({ id: 'new-board', type: 'frame', children: [instance] }, index);
  assert.match(result.issues[0], /estimated vertical offset 4.5 px/);
  assert.deepEqual(result.sample.label, { x: 158, width: 34 });
});

test('checks the declared alignment on automatically laid out icon and text', () => {
  const [bad] = scan(action({ auto: true, role: 'button', alignItems: 'start' }));
  assert.match(bad.issues[0], /Center the icon and label/);
  const [good] = scan(action({ auto: true, role: 'button' }));
  assert.deepEqual(good.issues, []);
  const overlap = action({ auto: true, role: 'button' });
  overlap.gap = -4;
  assert.match(scan(overlap)[0].issues[0], /boxes from overlapping/);
});

test('checks overlap with trailing icons and respects hidden labels', () => {
  const control = action({ role: 'button' });
  control.children[0].x = 62;
  assert.match(scan(control)[0].issues[0], /boxes from overlapping/);
  control.children[1].visible = false;
  assert.deepEqual(scan(control), []);
});
