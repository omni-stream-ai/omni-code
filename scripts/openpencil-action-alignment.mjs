const roles = new Set(['button', 'icon-button', 'nav-link', 'tab', 'chip', 'menu-item']);

function visible(node) {
  return node.visible !== false && node.opacity !== 0;
}

function mergeOverrides(base, overlay) {
  if (!overlay) return base ?? {};
  const merged = { ...base };
  for (const [id, patch] of Object.entries(overlay)) {
    merged[id] = { ...base?.[id], ...patch };
    if (patch.descendants) {
      merged[id].descendants = mergeOverrides(base?.[id]?.descendants, patch.descendants);
    }
  }
  return merged;
}

function resolveLayer(node, overrides, nodes) {
  const patch = overrides[node.id];
  const instance = patch ? { ...node, ...patch } : node;
  if (instance.type !== 'ref') return { node: instance, overrides };

  const master = nodes.get(instance.ref);
  if (!master) return { node: instance, overrides: {} };
  const inner = mergeOverrides(node.descendants, patch?.descendants);
  const root = { ...master, ...inner[master.id] };
  return {
    instance,
    node: {
      ...root,
      id: instance.id,
      sourceId: master.id,
      name: instance.name ?? root.name,
      role: instance.role ?? root.role,
      x: instance.x,
      y: instance.y,
      width: inner[master.id]?.width ?? instance.width ?? master.width,
      height: inner[master.id]?.height ?? instance.height ?? master.height,
      visible: visible(root) && visible(instance),
    },
    overrides: inner,
  };
}

function actionIcon(view, nodes) {
  const { node } = view;
  if (/^(material-icon-|brand-(github|figma)-icon$)/.test(node.sourceId ?? '')) return true;
  if (node.type !== 'frame' || !Number.isFinite(node.width) || !Number.isFinite(node.height) ||
      node.width > 32 || node.height > 32) return false;
  const visibleChildren = visibleLayers(view, nodes);
  return visibleChildren.length === 1 &&
    /^(material-icon-|brand-(github|figma)-icon$)/.test(visibleChildren[0].node.sourceId ?? '');
}

function insets(value) {
  if (Number.isFinite(value)) return [value, value, value, value];
  if (value?.length === 2) return [value[0], value[1], value[0], value[1]];
  return value?.length === 4 ? value : [0, 0, 0, 0];
}

function positions(parent, children) {
  if (!parent.layout || parent.layout === 'none') {
    return children.map(({ node }) => ({ x: node.x ?? 0, y: node.y ?? 0 }));
  }
  const horizontal = parent.layout === 'horizontal';
  if (!horizontal && parent.layout !== 'vertical') return [];
  const main = horizontal ? 'width' : 'height';
  const cross = horizontal ? 'height' : 'width';
  const [top, right, bottom, left] = insets(parent.padding);
  if (!Number.isFinite(parent[main]) || !children.every(({ node }) => Number.isFinite(node[main]))) return [];

  const start = horizontal ? left : top;
  const end = horizontal ? right : bottom;
  let gap = parent.gap ?? 0;
  const remaining = parent[main] - start - end -
    children.reduce((size, { node }) => size + node[main], 0) - gap * Math.max(0, children.length - 1);
  let cursor = start;
  if (parent.justifyContent === 'center') cursor += remaining / 2;
  if (parent.justifyContent === 'end') cursor += remaining;
  if (parent.justifyContent === 'space_between' && children.length > 1) gap += remaining / (children.length - 1);
  return children.map(({ node }) => {
    const mainPosition = cursor;
    cursor += node[main] + gap;
    const crossStart = horizontal ? top : left;
    let crossPosition = crossStart;
    if (parent.alignItems === 'center' || parent.alignItems === 'end') {
      const slack = parent[cross] - crossStart - (horizontal ? bottom : right) - node[cross];
      crossPosition += parent.alignItems === 'center' ? slack / 2 : slack;
    }
    return horizontal ? { x: mainPosition, y: crossPosition } : { x: crossPosition, y: mainPosition };
  });
}

function actionParts(view, children, nodes) {
  const { node } = view;
  if (node.type !== 'frame' || !Number.isFinite(node.height) || !Number.isFinite(node.width) ||
      node.layout === 'vertical') return null;
  const labels = children.filter(({ node }) => node.type === 'text');
  if (labels.length !== 1) return null;
  const label = labels[0];
  if (typeof label.node.content !== 'string' || !label.node.content.trim() || label.node.content.includes('\n')) {
    return null;
  }

  const semantic = roles.has(node.role);
  const icons = children.filter(child => actionIcon(child, nodes) ||
    (semantic && child.node.type === 'path' && child.node.width <= 32 && child.node.height <= 32));
  if (!icons.length || icons.length > 2) return null;
  // Untagged rows are inferred only when they are a compact label-and-icon pair.
  if (!semantic && (icons.length !== 1 || node.height > 56 || node.width > 350)) return null;
  return { label, icons };
}

function shiftsFor(action, children, offsets) {
  const { node, label, icons } = action;
  const horizontal = node.layout === 'horizontal';
  const shifts = [];
  if (horizontal && node.alignItems !== 'center') shifts.push('Center the icon and label in the horizontal layout');
  // PenNode's y for text is its box start. Its ink center is around 3/4 em
  // below that point in the project typeface. PNG measurements check the ink directly.
  const textY = (label.node.y ?? 0) + label.node.fontSize * 0.75;
  const labelX = offsets[children.indexOf(label)]?.x;
  for (const part of icons) {
    const icon = part.node;
    const iconY = (icon.y ?? 0) + icon.height / 2;
    const delta = Math.abs(iconY - textY);
    if (!horizontal && delta > 2) {
      shifts.push(`Align icon and label to one row (estimated vertical offset ${delta.toFixed(1)} px)`);
    }
    const iconX = offsets[children.indexOf(part)]?.x;
    const overlap = iconX < labelX ? iconX + icon.width - labelX : labelX + label.node.width - iconX;
    if (overlap > 0.5) {
      shifts.push('Keep the icon and label boxes from overlapping');
    }
  }
  return shifts;
}

export function visibleLayers({ node, overrides }, index) {
  return (node.children ?? []).map(child => resolveLayer(child, overrides, index))
    .filter(child => visible(child.node));
}

function walkVisibleLayout(board, index, visitor) {
  function walk(view, placement, parents, path) {
    const { node } = view;
    if (!visible(node) || parents.has(node.sourceId)) return;
    const children = visibleLayers(view, index);
    const offsets = positions(node, children);
    visitor(view, children, offsets, placement, path);
    if (node.sourceId) parents = new Set([...parents, node.sourceId]);
    for (const [i, child] of children.entries()) {
      const offset = offsets[i];
      const childPlacement = placement && offset && { x: placement.x + offset.x, y: placement.y + offset.y };
      walk(child, childPlacement, parents, `${path} / ${child.node.name ?? child.node.id}`);
    }
  }
  walk(resolveLayer(board, {}, index), { x: 0, y: 0 }, new Set(), board.name ?? board.id);
}

export function scanActionAlignment(board, index, visitor, inspectLayout) {
  walkVisibleLayout(board, index, (view, children, offsets, placement, path) => {
    inspectLayout?.(view, children, path, offsets, placement);
    const { node } = view;
    const parts = actionParts(view, children, index);
    if (parts) {
      const action = { node, path, ...parts };
      const origin = placement && Number.isFinite(placement.x) && Number.isFinite(placement.y)
        ? placement : null;
      const boxes = origin && [parts.label, ...parts.icons].map(part => {
        const offset = offsets[children.indexOf(part)];
        const width = part.node.width;
        return Number.isFinite(offset?.x) && Number.isFinite(width)
          ? { x: origin.x + offset.x, width }
          : null;
      });
      visitor(action, shiftsFor(action, children, offsets),
        boxes?.every(Boolean) ? { origin, label: boxes[0], icons: boxes.slice(1) } : null);
    }
  });
}
