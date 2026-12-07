const groups = {
  home: ['工作台与授权', {
    'home': '工作台',
    'home-loading': '加载中',
    'home-empty': '无项目或会话',
    'home-error': 'Bridge 请求失败',
    'home-reconnecting': '助手任务重连中',
    'home-connect': '连接 Bridge',
    'home-auth-pending': '等待设备授权',
    'home-local-install': '本机 Bridge 安装中',
    'home-local-install-failed': '本机 Bridge 安装失败',
    'bridge-setup-model': '配置安装助手模型',
    'bridge-setup-agent': '安装助手诊断',
    'home-conversation': '助手对话与任务分派',
    'home-history': '会话历史',
    'home-display': '工作台显示设置',
    'home-new-session': '新建会话',
  }],
  projects: ['项目与运行环境', {
    'projects': '项目列表',
    'projects-empty': '项目列表空态',
    'project': '项目详情',
    'project-empty': '项目没有会话',
    'project-search': '项目内搜索',
    'project-approval-policy': '项目审批提示词',
    'project-runtime': '项目运行环境',
    'project-runtime-empty': '无运行目标',
    'project-runtime-target': '配置运行目标',
  }],
  session: ['会话与执行', {
    'session': '会话与图片消息',
    'session-empty': '空会话',
    'session-running': '正在执行',
    'session-failed': '执行失败',
    'session-approval': '命令待审批',
    'session-streaming': '流式回复',
    'session-queued': '追问排队',
    'session-retrying': '执行恢复提示',
    'session-tools': '工具摘要',
    'session-tools-history': '工具历史',
    'session-tools-detail': '工具输出详情',
    'session-diff-summary': '文件变更摘要',
    'session-diff': '文件差异详情',
    'session-markdown': 'Markdown 消息',
    'session-file-preview': 'Markdown 文件预览',
    'session-image-fullscreen': '图片全屏预览',
    'session-media-error': '媒体加载失败',
    'session-call': '通话模式',
  }],
  composer: ['输入辅助', {
    'session-commands': '斜杠命令',
    'session-command-filter': '命令筛选',
    'session-command-applied': '命令填入输入框',
    'session-skills': '技能补全',
    'session-files': '文件引用补全',
    'session-attachments': '待发送附件',
  }],
  acceptance: ['自动验收', {
    'acceptance': '验收首页',
    'acceptance-empty': '无验收记录',
    'acceptance-start': '新建验收',
    'acceptance-installing': '安装验收组件',
    'acceptance-install-failed': '验收组件安装失败',
    'acceptance-environment': '验收环境配置',
    'acceptance-environment-running': '正在准备验收环境',
    'acceptance-environment-failed': '验收环境准备失败',
    'acceptance-plan': '测试用例待确认',
    'acceptance-running': '验收执行中',
    'acceptance-approval': '验收命令待审批',
    'acceptance-completed': '验收通过',
    'acceptance-evidence': '验收证据与录像入口',
    'acceptance-failed': '验收失败',
    'acceptance-recovery': '失败恢复与重试',
    'acceptance-recording-loading': '验收录像加载中',
    'acceptance-recording-error': '验收录像不可用',
    'acceptance-desktop-loading': '正在连接验收桌面',
    'acceptance-desktop-error': '验收桌面不可用',
  }],
  settings: ['设置与扩展', {
    'settings': '设置',
    'settings-speech': '语音设置',
    'settings-model-providers': '模型提供方',
    'settings-model-editor': '新增模型提供方',
    'settings-shortcuts': '键盘快捷键',
    'settings-ai-approval': '全局审批提示词',
    'settings-mcp': 'MCP 服务',
    'settings-mcp-unavailable': 'MCP 运行时不可用',
    'settings-mcp-editor': '配置 MCP 服务',
    'settings-pi-plugins': 'Pi 插件',
    'settings-pi-install': '安装 Pi 插件',
  }],
};

const gallery = document.querySelector('#gallery');
const navigation = document.querySelector('#groups');
const device = document.querySelector('#device');
const theme = document.querySelector('#theme');
const scenes = new Map();

function element(tag, label, parent) {
  const node = document.createElement(tag);
  if (label) node.textContent = label;
  parent.append(node);
  return node;
}

function renderScreens(details) {
  const { key, label, list } = scenes.get(details);
  list.replaceChildren();
  const devices = device.value === 'all' ? ['mobile', 'desktop'] : [device.value];
  const themes = theme.value === 'all' ? ['light', 'dark'] : [theme.value];
  for (const selectedDevice of devices) {
    for (const selectedTheme of themes) {
      const path = `current/previews/${selectedDevice}-${key}-${selectedTheme}.png`;
      const caption = `${selectedDevice === 'desktop' ? '桌面' : '移动'} · ${selectedTheme === 'dark' ? '深色' : '浅色'}`;
      const figure = element('figure', '', list);
      element('figcaption', caption, figure);
      const link = element('a', '', figure);
      link.href = path;
      const image = element('img', '', link);
      image.loading = 'lazy';
      image.src = path;
      image.alt = `${label} · ${caption}`;
    }
  }
}

for (const [groupId, [heading, entries]] of Object.entries(groups)) {
  element('a', heading, navigation).href = `#${groupId}`;
  const section = element('section', '', gallery);
  section.id = groupId;
  element('h2', heading, section);
  const grid = element('div', '', section);
  grid.className = 'gallery';
  for (const [key, label] of Object.entries(entries)) {
    const details = element('details', '', grid);
    details.id = `scene-${key}`;
    element('summary', label, details);
    const list = element('div', '', details);
    list.className = 'screens';
    scenes.set(details, { key, label, list });
    details.addEventListener('toggle', () => {
      if (details.open) renderScreens(details);
    });
  }
}

for (const filter of [device, theme]) {
  filter.addEventListener('change', () => {
    for (const details of scenes.keys()) {
      if (details.open) renderScreens(details);
    }
  });
}

document.querySelector('#count').textContent = `${scenes.size} 个场景 · ${scenes.size * 4} 张截图`;

function openLinkedScene() {
  const target = document.getElementById(location.hash.slice(1));
  if (scenes.has(target)) {
    target.open = true;
    target.scrollIntoView();
  }
}

if (location.hash) openLinkedScene();
else scenes.keys().next().value.open = true;
window.addEventListener('hashchange', openLinkedScene);
