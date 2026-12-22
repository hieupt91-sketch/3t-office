/**
 * VN Writer U-L5 — thư viện dấu đầu dòng / đánh số.
 */
import assert from "node:assert/strict";
import { WriterAdapter } from "../../adapters/libreoffice/writer/writer-adapter.js";
import { WRITER_LIST_GALLERY } from "../../apps/writer/writer-list-gallery.js";
import { WRITER_RIBBON_TABS } from "../../apps/writer/writer-ribbon.js";
import { WRITER_COMMANDS } from "../../platform/commands/command-definitions.js";
import { WRITER_HELP_ENTRIES } from "../../platform/help/entries-writer.js";
import { viStrings } from "../../platform/i18n/strings-vi.js";
import { enStrings } from "../../platform/i18n/strings-en.js";

function adapterWithBody(innerHTML) {
  const body = { innerHTML };
  const editor = { querySelector: selector => selector === ".vno-writer-body" ? body : null };
  return { adapter: new WriterAdapter(editor), body };
}

export async function runWriterListGalleryTests() {
  const results = [];
  const test = async (name, fn) => {
    try { await fn(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.stack || error.message }); }
  };

  await test("U-L5 Ribbon: Dấu đầu dòng và Đánh số mở đúng gallery kiểu", () => {
    const home = WRITER_RIBBON_TABS.find(tab => tab.id === "home");
    const row = home.groups.find(group => group.id === "paragraph").items[0].items[0].items;
    const bullet = row.find(item => item.id === "writer.list.bullet");
    const numbered = row.find(item => item.id === "writer.list.numbered");
    assert.equal(bullet.type, "dropdown");
    assert.equal(numbered.type, "dropdown");
    assert.deepEqual(bullet.items.map(item => item.args), [null, "disc", "square", "dash", "arrow"]);
    assert.deepEqual(numbered.items.map(item => item.args), [null, "decimal-period", "decimal-paren", "lower-alpha-paren", "lower-roman-period", "upper-alpha-period"]);
    assert.ok(bullet.items.some(item => item.commandId === "writer.list.none"));
    assert.ok(numbered.items.some(item => item.commandId === "writer.list.none"));
  });

  await test("U-L5 i18n/help: mọi mục gallery có VI/EN và hướng dẫn cụ thể", () => {
    const keys = [...WRITER_LIST_GALLERY.bullet, ...WRITER_LIST_GALLERY.numbering].map(item => item.labelKey);
    for (const key of keys) {
      assert.ok(viStrings.commands[key]?.label, `Thiếu VI ${key}`);
      assert.ok(enStrings.commands[key]?.label, `Thiếu EN ${key}`);
    }
    assert.ok(viStrings.commands["writer.list.none"]?.label);
    assert.ok(enStrings.commands["writer.list.none"]?.label);
    assert.ok(WRITER_COMMANDS.some(command => command.id === "writer.list.none"));
    const help = WRITER_HELP_ENTRIES.find(entry => entry.id === "writer.list.gallery");
    assert.ok(help);
    assert.equal(help.ribbon.tabId, "home");
    assert.equal(help.ribbon.group, "Đoạn văn");
    assert.match(help.steps.join(" "), /Dấu chấm tròn.*Ô vuông.*Dấu gạch.*Mũi tên/);
    assert.match(help.steps.join(" "), /1\. 2\. 3\..*1\).*a\).*i\..*A\./);
  });

  await test("U-L5 behavior: chọn bullet tạo danh sách có marker", () => {
    const { adapter, body } = adapterWithBody("<p>Một</p><p>Hai</p>");
    assert.equal(adapter.applyListGalleryStyle("bullet", "disc"), true);
    assert.match(body.innerHTML, /<ul class="vno-list-bullet-disc"/);
    assert.match(body.innerHTML, /<li>Một<\/li><li>Hai<\/li>/);
  });

  await test("U-L5 behavior: chọn numbering tạo đúng kiểu và thứ tự", () => {
    const { adapter, body } = adapterWithBody("<p>Một</p><p>Hai</p><p>Ba</p>");
    assert.equal(adapter.applyListGalleryStyle("number", "decimal-paren"), true);
    assert.match(body.innerHTML, /<ol class="vno-list-number-decimal-paren"[^>]*type="1"/);
    assert.match(body.innerHTML, /<li>Một<\/li><li>Hai<\/li><li>Ba<\/li>/);
    assert.match(body.innerHTML, /list-style-type: none/);
  });

  await test("U-L5 behavior: Không bỏ danh sách nhưng giữ nội dung", () => {
    const { adapter, body } = adapterWithBody('<ol class="vno-list-number-lower-alpha-paren"><li>Một</li><li>Hai</li></ol>');
    assert.equal(adapter.clearListFormatting(), true);
    assert.equal(body.innerHTML, "<p>Một</p><p>Hai</p>");
  });

  await test("U-L5 FODT: style gallery giữ được kiểu list khi serialize", () => {
    const { adapter } = adapterWithBody('<ul class="vno-list-bullet-arrow"><li>Mũi tên</li></ul><ol class="vno-list-number-lower-roman-period"><li>Mục một</li></ol>');
    const fodt = adapter.serializeToFodt();
    assert.match(fodt, /style:name="LBulletArrow"/);
    assert.match(fodt, /text:bullet-char="→"/);
    assert.match(fodt, /style:name="LNumberLowerRomanPeriod"/);
    assert.match(fodt, /style:num-format="i"/);
  });

  return results;
}

