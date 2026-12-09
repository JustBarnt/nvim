-- XML schemas for lemminx (lua/utils/xml.lua): reading schemas, picking one per namespace, the catalog, asking about
-- namespaces with more than one schema, and the wiring in the config.
local H = dofile("tests/helpers.lua")
local xml = require("utils.xml")

local eq = MiniTest.expect.equality

--- A schema file with a targetNamespace (nil for none) and xs:include lines.
---@param path string
---@param ns? string
---@param includes? string[]
local function write_xsd(path, ns, includes)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local lines = {
    '<?xml version="1.0"?>',
    '<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"'
      .. (ns and (' targetNamespace="' .. ns .. '"') or "")
      .. ">",
  }
  for _, inc in ipairs(includes or {}) do
    table.insert(lines, '  <xs:include schemaLocation="' .. inc .. '"/>')
  end
  table.insert(lines, "</xs:schema>")
  vim.fn.writefile(lines, path)
end

local dir
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      dir = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(dir, "p")
    end,
    post_case = function()
      vim.fn.delete(dir, "rf")
    end,
  },
}

T["read_schema"] = function()
  write_xsd(dir .. "/a/main.xsd", "urn:a", { "parts/core.xsd", "http://example.com/remote.xsd" })
  write_xsd(dir .. "/none.xsd", nil)
  local s = xml.read_schema(dir .. "/a/main.xsd")
  eq(s.ns, "urn:a")
  -- Relative includes become comparable keys; a URL include isn't a file in the folder.
  eq(s.includes, { (dir .. "/a/parts/core.xsd"):lower() })
  eq(xml.read_schema(dir .. "/none.xsd"), nil)
end

T["pick"] = MiniTest.new_set()

T["pick"]["a schema split into files resolves to the one that includes the rest"] = function()
  -- As MSBuild's: Microsoft.Build.xsd includes the Core and Commontypes files of the same namespace.
  write_xsd(dir .. "/Microsoft.Build.xsd", "urn:msbuild", { "MSBuild/Core.xsd", "MSBuild/Commontypes.xsd" })
  write_xsd(dir .. "/MSBuild/Core.xsd", "urn:msbuild")
  write_xsd(dir .. "/MSBuild/Commontypes.xsd", "urn:msbuild")
  local picked, conflicts = xml.pick(xml.scan { dir }, {})
  eq(picked["urn:msbuild"], dir .. "/Microsoft.Build.xsd")
  eq(conflicts, {})
end

T["pick"]["two separate schemas: first by path and a conflict, or the saved choice"] = function()
  write_xsd(dir .. "/a.xsd", "urn:x")
  write_xsd(dir .. "/b.xsd", "urn:x")
  local picked, conflicts = xml.pick(xml.scan { dir }, {})
  eq(picked["urn:x"], dir .. "/a.xsd")
  eq(conflicts, { { ns = "urn:x", paths = { dir .. "/a.xsd", dir .. "/b.xsd" } } })
  picked, conflicts = xml.pick(xml.scan { dir }, { ["urn:x"] = dir .. "/b.xsd" })
  eq(picked["urn:x"], dir .. "/b.xsd")
  eq(conflicts, {})
end

T["pick"]["XSL gets the W3C's XSLT 2.0 schema; XMLSchema stays lemminx's own"] = function()
  -- Visual Studio's cache has an XSLT 1.0 xslt.xsd and an xsdschema.xsd.
  write_xsd(dir .. "/xslt.xsd", "http://www.w3.org/1999/XSL/Transform")
  write_xsd(dir .. "/xsdschema.xsd", "http://www.w3.org/2001/XMLSchema")
  local picked = xml.pick(xml.scan { dir }, {})
  -- 2.0, not 3.0: lemminx can't read the 3.0 schema (XSD 1.1), and validates nothing with it.
  eq(picked["http://www.w3.org/1999/XSL/Transform"], "https://www.w3.org/2007/schema-for-xslt20.xsd")
  eq(picked["http://www.w3.org/2001/XMLSchema"], nil)
end

T["catalog lines: file uris, urls kept, attributes escaped"] = function()
  local lines = xml.catalog_lines {
    ["urn:a&b"] = "C:/Schemas/My Schema.xsd",
    ["urn:web"] = "https://example.com/s.xsd",
  }
  eq(lines[3], '<catalog xmlns="urn:oasis:names:tc:entity:xmlns:xml:catalog">')
  eq(lines[4], '  <uri name="urn:a&amp;b" uri="file:///C:/Schemas/My%20Schema.xsd"/>')
  eq(lines[5], '  <uri name="urn:web" uri="https://example.com/s.xsd"/>')
  eq(lines[6], "</catalog>")
end

T["build writes the catalog for the given folders"] = function()
  write_xsd(dir .. "/schemas/order.xsd", "urn:test:order")
  local out = dir .. "/out/catalog.xml"
  local built = xml.build { dirs = { dir .. "/schemas" }, state = { dirs = {}, choices = {} }, out = out }
  -- The order schema and the fixed XSL entry.
  eq(built.count, 2)
  local text = table.concat(vim.fn.readfile(out), "\n")
  eq(text:find('name="urn:test:order"', 1, true) ~= nil, true)
end

T["catalogs adds the hand-written catalog when it exists"] = function()
  local user_catalog = xml.user_catalog
  xml.user_catalog = function()
    return dir .. "/catalog.xml"
  end
  eq(#xml.catalogs(), 1)
  vim.fn.writefile({ "<catalog/>" }, dir .. "/catalog.xml")
  eq(xml.catalogs(), { xml.catalog_path(), dir .. "/catalog.xml" })
  xml.user_catalog = user_catalog
end

T["namespaces declared by a document"] = function()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
    '<order xmlns="urn:a" xmlns:x="urn:b"',
    "       xmlns:xsi='http://www.w3.org/2001/XMLSchema-instance'>",
    "</order>",
  })
  eq(xml.namespaces(buf), { "urn:a", "urn:b", "http://www.w3.org/2001/XMLSchema-instance" })
  vim.api.nvim_buf_delete(buf, { force = true })
end

T["a conflict is asked about only when a document uses it, once"] = function()
  local build, select = xml.build, vim.ui.select
  local prompts = {}
  xml.build = function()
    return {
      catalog = "",
      count = 0,
      conflicts = { { ns = "urn:used", paths = { "a", "b" } }, { ns = "urn:unused", paths = { "c", "d" } } },
    }
  end
  vim.ui.select = function(_, opts, cb)
    table.insert(prompts, opts.prompt)
    cb(nil)
  end
  xml.on_lemminx_start()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { '<doc xmlns="urn:used"/>' })
  xml.check_buffer(buf)
  xml.check_buffer(buf)
  vim.wait(200, function()
    return false
  end, 10)
  xml.build, vim.ui.select = build, select
  vim.api.nvim_buf_delete(buf, { force = true })
  eq(prompts, { "Schema for urn:used" })
end

T["XmlSchemaAdd: a folder is used in place, a file is copied"] = function()
  write_xsd(dir .. "/folder/one.xsd", "urn:one")
  write_xsd(dir .. "/two.xsd", "urn:two")
  local state_path = xml.state_path
  xml.state_path = function()
    return dir .. "/state.json"
  end
  local personal = xml.personal_dir
  xml.personal_dir = function()
    return dir .. "/personal"
  end
  local notify = vim.notify
  vim.notify = function() end
  xml.add(dir .. "/folder")
  xml.add(dir .. "/two.xsd")
  vim.notify = notify
  local state = xml.read_state()
  xml.state_path, xml.personal_dir = state_path, personal
  eq(state.dirs, { dir .. "/folder" })
  eq(vim.uv.fs_stat(dir .. "/personal/two.xsd") ~= nil, true)
end

T["wiring: lemminx reads the generated catalog; the commands exist in the terminal"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local result = child.lua([[
    return {
      catalogs = vim.lsp.config.lemminx.settings.xml.catalogs[1] == Utils.xml.catalog_path(),
      add = vim.fn.exists(":XmlSchemaAdd"),
      show = vim.fn.exists(":XmlSchemas"),
    }
  ]])
  child.stop()
  eq(result, { catalogs = true, add = 2, show = 2 })
end

T["MSBuild files: schema validation off, lemminx's default filters kept"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local filters = child.lua_get("vim.lsp.config.lemminx.settings.xml.validation.filters")
  child.stop()
  local by_pattern = {}
  for _, f in ipairs(filters) do
    by_pattern[f.pattern] = f
  end
  -- lemminx's own two, in case a list replaces them.
  eq(by_pattern["**.exsd"] ~= nil, true)
  eq(by_pattern["**{.project,.classpath,plugin.xml,feature.xml,category.xml,.target,.product}"] ~= nil, true)
  local msbuild = by_pattern[xml.msbuild_pattern]
  eq(msbuild.schema, { enabled = "never" })
  for _, ext in ipairs { ".vcxproj", ".vcxproj.filters", ".csproj", ".props", ".targets" } do
    eq({ ext, xml.msbuild_pattern:find(ext, 1, true) ~= nil }, { ext, true })
  end
end

return T
