import fs from 'node:fs';
const apps = [
  { name: 'DOC (Writer)', file: 'E:/VNOffice-merge-1711/apps/writer/writer-ribbon.js' },
  { name: 'SHEET', file: 'E:/VNOffice-merge-1711/apps/sheet/sheet-ribbon.js' },
  { name: 'SLIDE', file: 'E:/VNOffice-merge-1711/apps/slides/slides-ribbon.js' },
];
let out = '';
let totalTabs = 0, totalGroups = 0, totalCmds = 0;
for (const app of apps) {
  const txt = fs.readFileSync(app.file, 'utf8');
  const lines = txt.split(/\r?\n/);
  out += `\n## ${app.name}\n`;
  let curTabCmds = 0, appTabs = 0, appGroups = 0, appCmds = 0;
  let pendingLabel = null;
  for (let i = 0; i < lines.length; i++) {
    const L = lines[i];
    const lab = L.match(/label\s*:\s*["']([^"']+)["']/);
    const labKey = L.match(/labelKey\s*:\s*["']([^"']+)["']/);
    if (lab) pendingLabel = lab[1];
    if (labKey) {
      const key = labKey[1];
      if (/\.tab\./.test(key)) { out += `\n### Tab: ${pendingLabel || key}\n`; appTabs++; totalTabs++; }
      else if (/\.group\./.test(key)) { out += `- **Nhóm:** ${pendingLabel || key}\n`; appGroups++; totalGroups++; }
      pendingLabel = null;
    }
    // commandIds (buttons/toggles/dropdowns)
    const cmds = [...L.matchAll(/commandId\s*:\s*["']([^"']+)["']/g)];
    for (const c of cmds) { out += `    - \`${c[1]}\`\n`; appCmds++; totalCmds++; }
  }
  out += `\n_(${app.name}: ${appTabs} tab, ${appGroups} nhóm, ${appCmds} lệnh trên ribbon)_\n`;
}
const header = `# AUDIT_FUNCTIONS — Danh muc tinh nang tren Ribbon (Phase 1 survey)\n\nMoi truong: ban cai 0.9.16 (app-install), vn-main 91a822a9. Trich tu dinh nghia ribbon, chua kiem thu tuong tac (trang thai = CHUA_TEST).\n\nTong: ${totalTabs} tab, ${totalGroups} nhom, ${totalCmds} lenh tren ribbon (chua ke context menu, dialog, submenu).\n`;
fs.writeFileSync('E:/VNOffice-merge-1711/docs/qa/_ribbon-catalog.md', header + out, 'utf8');
console.log('TABS ' + totalTabs + ' GROUPS ' + totalGroups + ' CMDS ' + totalCmds);
