export const expandedNavigationId = 'workspace-expanded-navigation';
export const compactNavigationId = 'workspace-collapsed-navigation';
export const drawerNavigationId = 'workspace-mobile-drawer';
export const categoryNavigationId = 'supp-category-nav';

export const navigationGrids = new Map([
  [expandedNavigationId, { iconX: 38, labelX: 60, labelWidth: 120, firstY: 91, pitch: 48, brandY: 32 }],
  [compactNavigationId, { iconX: 32, firstY: 91, pitch: 48, brandY: 32 }],
  [drawerNavigationId, { iconX: 37, labelX: 58, labelWidth: 224, firstY: 91, pitch: 48, brandY: 32, closeX: 287 }],
  [categoryNavigationId, { iconX: 18, labelX: 35, firstY: 20, pitch: 44 }],
]);

export function navigationRows(container) {
  const children = container.children ?? [];
  const grouped = children.filter(child => child.type === 'frame' && !child.reusable).map(frame => ({
    frame,
    icon: frame.children?.find(child => child.type === 'path'),
    label: frame.children?.find(child => child.type === 'text'),
  })).filter(({ icon, label }) => icon || label);
  const flat = children.filter(child => child.type === 'path').map(icon => ({
    icon, label: children.find(child => child.type === 'text' && child.name === icon.name),
  }));
  const centerY = ({ frame, icon }) => (frame?.y ?? 0) + (icon ? icon.y + icon.height / 2 : 0);
  return [...grouped, ...flat].sort((a, b) => centerY(a) - centerY(b));
}
