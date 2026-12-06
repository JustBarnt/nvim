-- Visual Studio solutions as a tree (lua/utils/solution.lua): solution folders, projects and solution items from a .sln
-- and a .slnx (tests/fixtures/solution/, the same solution written both ways), and the cases around them.
local solution = require("utils.solution")

local eq = MiniTest.expect.equality

local fixtures = vim.fs.normalize(vim.fn.getcwd()) .. "/tests/fixtures/solution"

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

--- The tree as Solution Explorer shows it: one line per node, two spaces per level, kind then name.
---@param root utils.solution.Node
---@return string[]
local function outline(root)
  local lines = {}
  local function visit(node, depth)
    table.insert(lines, ("  "):rep(depth) .. node.kind .. " " .. node.name)
    for _, child in ipairs(node.children) do
      visit(child, depth + 1)
    end
  end
  visit(root, 0)
  return lines
end

--- A node found by its name.
---@param root utils.solution.Node
---@param name string
---@return utils.solution.Node?
local function find(root, name)
  for node in solution.walk(root) do
    if node.name == name then
      return node
    end
  end
end

T[".sln: solution folders nested by NestedProjects, solution items under their folder"] = function()
  local root = assert(solution.read(fixtures .. "/App.sln"))
  eq(outline(root), {
    "solution App.sln",
    "  project App",
    "  folder Libraries",
    "    folder Core Libraries",
    "      project Core",
    "    project Utils",
    "  project Tool",
    "  folder Solution Items",
    "    file .editorconfig",
    "    file README.md",
  })
  eq(find(root, "Core").path, fixtures .. "/src/Core/Core.vcxproj")
  eq(find(root, "README.md").path, fixtures .. "/docs/README.md")
end

T[".slnx: folders from their path names, entities decoded"] = function()
  local root = assert(solution.read(fixtures .. "/App.slnx"))
  eq(outline(root), {
    "solution App.slnx",
    "  folder Libraries",
    "    project Utils",
    "    folder Core Libraries",
    "      project Core",
    "  folder Solution Items",
    "    file .editorconfig",
    "    file README.md",
    "  project App",
    "  project Tool",
    "  project Lab",
  })
  -- Written with backslashes in the .slnx.
  eq(find(root, "Utils").path, fixtures .. "/src/Utils/Utils.vcxproj")
  eq(find(root, "Lab").path, fixtures .. "/tools/R&D/Lab.vcxproj")
end

T["project types by extension; ids unique and the same on every read"] = function()
  local first = assert(solution.read(fixtures .. "/App.sln"))
  eq(find(first, "App").type, "cpp")
  eq(find(first, "Tool").type, "csharp")
  local ids, seen = {}, {}
  for node in solution.walk(first) do
    eq(seen[node.id], nil)
    seen[node.id] = true
    table.insert(ids, node.id)
  end
  local again = {}
  for node in solution.walk(assert(solution.read(fixtures .. "/App.sln"))) do
    table.insert(again, node.id)
  end
  eq(again, ids)
end

T["projects: every project in the tree's order, C# included"] = function()
  eq(
    vim.tbl_map(function(p)
      return p.name
    end, solution.projects(fixtures .. "/App.sln")),
    { "App", "Core", "Utils", "Tool" }
  )
end

T["a project file alone is a solution of one project"] = function()
  vim.fn.writefile({ "<Project/>" }, dir .. "/Lib.vcxproj")
  local root = assert(solution.read(dir .. "/Lib.vcxproj"))
  eq(outline(root), { "solution Lib.vcxproj", "  project Lib" })
end

T["missing files: nil and a reason, and no projects"] = function()
  local root, err = solution.read(dir .. "/nothing.sln")
  eq(root, nil)
  eq(err, "not found: " .. dir .. "/nothing.sln")
  eq(solution.read(dir .. "/nothing.vcxproj"), nil)
  eq(solution.projects(dir .. "/nothing.sln"), {})
end

T[".sln with CRLF line ends, and a nesting whose parent is missing"] = function()
  local lines = {
    'Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "A", "a\\A.vcxproj", "{00000000-0000-0000-0000-00000000000A}"',
    "EndProject",
    "Global",
    "\tGlobalSection(NestedProjects) = preSolution",
    "\t\t{00000000-0000-0000-0000-00000000000A} = {00000000-0000-0000-0000-0000000000FF}",
    "\tEndGlobalSection",
    "EndGlobal",
  }
  local f = assert(io.open(dir .. "/crlf.sln", "wb"))
  f:write(table.concat(lines, "\r\n") .. "\r\n")
  f:close()
  local root = assert(solution.read(dir .. "/crlf.sln"))
  eq(outline(root), { "solution crlf.sln", "  project A" })
  eq(root.children[1].path, dir .. "/a/A.vcxproj")
end

T["items"] = MiniTest.new_set()

--- A project's items as an outline, the project line left out.
---@param project utils.solution.Node
---@return string[]
local function items_outline(project)
  project.children = solution.items(project)
  local lines = outline(project)
  table.remove(lines, 1)
  return vim.tbl_map(function(l)
    return l:sub(3)
  end, lines)
end

---@param path string
---@param lines string[]
local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
end

T["items"][".vcxproj with .filters: nested filters, empty ones kept, unfiltered items at the top"] = function()
  local root = assert(solution.read(fixtures .. "/App.sln"))
  local app = assert(find(root, "App"))
  eq(items_outline(app), {
    "filter Source Files",
    "  filter Net",
    "    file socket.cpp",
    "    file socket.h",
    "  file main.cpp",
    "filter Header Files",
    "  file app.h",
    "filter Third Party",
    "  file format.cc",
    "filter Empty",
    "file $(GeneratedDir)version.cpp",
    "file app.rc",
    "file assets\\*.png",
    "file notes.txt",
    "file readme first.md",
  })
  -- $(ThirdParty) is the project's own property, made of $(SolutionDir); the Debug-only value is ignored.
  eq(find(app, "format.cc").path, fixtures .. "/third_party/fmt/format.cc")
  eq(find(app, "socket.h").path, fixtures .. "/src/App/net/socket.h")
  eq(find(app, "$(GeneratedDir)version.cpp").warning, "$(GeneratedDir) isn't defined in the project")
  eq(find(app, "$(GeneratedDir)version.cpp").path, nil)
  eq(find(app, "assets\\*.png").warning, "a wildcard")
end

T["items"][".vcxproj without .filters: the default filters by extension, a duplicate once"] = function()
  local root = assert(solution.read(fixtures .. "/App.sln"))
  eq(items_outline(assert(find(root, "Core"))), {
    "filter Source Files",
    "  file engine.cpp",
    "  file pch.cpp",
    "filter Header Files",
    "  file engine.h",
    "  file pch.h",
    "filter Resource Files",
    "  file core.rc",
    "file core.natvis",
  })
end

T["items"]["SDK C# project: its folder without bin, obj and dot folders, plus linked and outside items"] = function()
  write(dir .. "/Tool/Tool.csproj", {
    '<Project Sdk="Microsoft.NET.Sdk">',
    '  <!-- <Compile Include="..\\gone.cs" /> -->',
    "  <PropertyGroup><SharedDir>..\\shared\\</SharedDir></PropertyGroup>",
    "  <ItemGroup>",
    '    <Compile Include="$(SharedDir)Log.cs" Link="Shared\\Log.cs" />',
    '    <Compile Include="..\\shared\\Common.cs" />',
    '    <None Include="Program.cs" CopyToOutputDirectory="Always" />',
    '    <Content Include="@(Generated)" />',
    "  </ItemGroup>",
    "</Project>",
  })
  for _, f in ipairs {
    "Program.cs",
    "Models/User.cs",
    "bin/Debug/Tool.dll",
    "obj/project.assets.json",
    ".vs/state.json",
    "Nested/bin/Keep.cs",
    ".editorconfig",
    "Tool.csproj.user",
  } do
    write(dir .. "/Tool/" .. f, { "" })
  end
  local project = assert(solution.read(dir .. "/Tool/Tool.csproj")).children[1]
  eq(items_outline(project), {
    "file .editorconfig",
    "dir Models",
    "  file User.cs",
    "dir Nested",
    "  dir bin",
    "    file Keep.cs",
    "file Program.cs",
    "dir Shared",
    "  file Log.cs",
    "file Common.cs",
    "file @(Generated)",
  })
  eq(find(project, "Log.cs").path, dir .. "/shared/Log.cs")
  eq(find(project, "Common.cs").path, dir .. "/shared/Common.cs")
  eq(find(project, "@(Generated)").warning, "@(Generated) isn't defined in the project")
end

T["items"]["old-style C# project: only its items, Link and empty folders"] = function()
  write(dir .. "/Old/Old.csproj", {
    '<Project ToolsVersion="15.0" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">',
    "  <ItemGroup>",
    '    <Reference Include="System" />',
    '    <Compile Include="Properties\\AssemblyInfo.cs" />',
    '    <Compile Include="Form1.cs" />',
    '    <Compile Include="..\\Shared\\Util.cs"><Link>Util.cs</Link></Compile>',
    '    <Folder Include="Empty\\" />',
    "  </ItemGroup>",
    "</Project>",
  })
  write(dir .. "/Old/NotInProject.cs", { "" })
  eq(items_outline(assert(solution.read(dir .. "/Old/Old.csproj")).children[1]), {
    "dir Empty",
    "dir Properties",
    "  file AssemblyInfo.cs",
    "file Form1.cs",
    "file Util.cs",
  })
end

T["items"]["read again only when the project or its .filters changes; other types have none"] = function()
  write(dir .. "/P/P.vcxproj", { '<Project><ItemGroup><ClCompile Include="a.cpp" /></ItemGroup></Project>' })
  local project = assert(solution.read(dir .. "/P/P.vcxproj")).children[1]
  local first = solution.items(project)
  eq(solution.items(project) == first, true)
  write(dir .. "/P/P.vcxproj.filters", {
    '<Project><ItemGroup><Filter Include="Src" /></ItemGroup>',
    '<ItemGroup><ClCompile Include="a.cpp"><Filter>Src</Filter></ClCompile></ItemGroup></Project>',
  })
  eq(items_outline(project), { "filter Src", "  file a.cpp" })

  write(dir .. "/W/W.wixproj", { "<Project />" })
  eq(solution.items(assert(solution.read(dir .. "/W/W.wixproj")).children[1]), {})
end

return T
