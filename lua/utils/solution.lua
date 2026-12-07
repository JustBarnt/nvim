-- Visual Studio solutions as a tree: the solution, its solution folders, its projects and its solution items, read from
-- the .sln or .slnx as text (no MSBuild). The solution view's data layer (lua/utils/solution_view.lua) and the
-- project list of :VcxprojDatabase (lua/utils/vcxproj.lua) both come from here.
-- Spec: https://claude.ai/artifact/KskXq75AZbnvY6CSo1yyoo

---@class utils.solution
local M = {}

---@alias utils.solution.Kind "solution"|"folder"|"project"|"filter"|"dir"|"file"
---@alias utils.solution.ProjectType "cpp"|"csharp"|"vb"|"fsharp"|"other"

---@class utils.solution.Node
---@field kind utils.solution.Kind folder = solution folder; filter = a .vcxproj filter; dir = a C# project's folder
---@field id string unique in its solution, stable between reads: the open/closed state of the view is kept by it
---@field name string
---@field path? string absolute, normalized: the solution, a project, a file; nil for a file whose path is unresolved
---@field type? utils.solution.ProjectType projects only
---@field solution? string projects only: the solution's path, for $(SolutionDir)
---@field warning? string why a file's path couldn't be resolved: a macro, a wildcard or an item list
---@field children utils.solution.Node[] in the file's order; a project's come from M.items

-- In a .sln a solution folder is written as a project of this type.
local FOLDER_TYPE = "2150E333-8FDC-42A3-9474-1A3956D46DE8"

-- By extension: the type GUIDs vary (C# has an old and an SDK one), and a .slnx usually leaves them out.
---@type table<string, utils.solution.ProjectType>
local PROJECT_TYPES = { vcxproj = "cpp", csproj = "csharp", vbproj = "vb", fsproj = "fsharp" }

--- A solution or project file's text, ready for the patterns below: binary mode, so the \r of CRLF stays for the
--- line patterns to handle rather than io changing it; nil when it can't be opened.
---@param path string
---@return string?
local function read(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  -- A UTF-8 byte order mark, which Visual Studio writes. XML comments go too: a commented-out item isn't in the project.
  return (text:gsub("^\239\187\191", ""):gsub("<!%-%-.-%-%->", ""))
end

--- A path's extension in lower case ("vcxproj"), "" without one. Lower case because Windows paths ignore case and
--- projects are written either way (App.VCXPROJ turns up in old solutions).
---@param path string
---@return string
local function ext(path)
  return (path:match("%.([^./\\]+)$") or ""):lower()
end

--- A path from a solution, relative to its folder and written with backslashes, made absolute and normalized.
---@param dir string
---@param rel string
---@return string
local function resolve(dir, rel)
  rel = rel:gsub("\\", "/")
  if rel:match("^%a:") or rel:match("^/") then
    return vim.fs.normalize(rel)
  end
  return vim.fs.normalize(vim.fs.joinpath(dir, rel))
end

--- XML's five predefined entities decoded (&amp; and the rest). A full XML parser would be overkill for reading paths
--- out of attributes, and these are the only escapes Visual Studio writes into them (R&D becomes R&amp;D).
---@param text string
---@return string
local function unescape(text)
  local entities = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }
  return (text:gsub("&(%a+);", function(name)
    return entities[name]
  end))
end

--- An attribute's value from a tag's attribute text, entities decoded.
---@param attrs string
---@param name string
---@return string?
local function attr(attrs, name)
  local value = attrs:match("%f[%w]" .. name .. '%s*=%s*"([^"]*)"')
  return value and unescape(value)
end

--- A project's node. Its id is its path in lower case: stable between reads (the view keeps open state by id) and the
--- same whichever case a solution spells it in. The solution's path rides along for $(SolutionDir) in its items.
---@param path string
---@param solution string
---@return utils.solution.Node
local function project_node(path, solution)
  return {
    kind = "project",
    id = "project:" .. path:lower(),
    name = vim.fs.basename(path):gsub("%.[^.]+$", ""),
    path = path,
    type = PROJECT_TYPES[ext(path)] or "other",
    solution = solution,
    children = {},
  }
end

--- A solution item's node (a file under a solution folder, as README.md in "Solution Items"). Project files get
--- their nodes from add_file, whose ids include the project, since one file can belong to two projects.
---@param path string
---@return utils.solution.Node
local function file_node(path)
  return { kind = "file", id = "file:" .. path:lower(), name = vim.fs.basename(path), path = path, children = {} }
end

--- A .sln: Project(...) lines in order, solution items inside folders, then NestedProjects moves children under their
--- folders. Whatever names a missing parent stays at the top, as Visual Studio shows it.
---@param root utils.solution.Node
---@param text string
---@param dir string
local function read_sln(root, text, dir)
  local by_guid = {} ---@type table<string, utils.solution.Node>
  local order = {} ---@type utils.solution.Node[]
  local current ---@type utils.solution.Node?
  local in_items = false
  for line in text:gmatch("[^\r\n]+") do
    local type_guid, name, rel, guid = line:match('^Project%("{([^}]+)}"%)%s*=%s*"([^"]*)",%s*"([^"]*)",%s*"{([^}]+)}"')
    if type_guid then
      if type_guid:upper() == FOLDER_TYPE then
        current = { kind = "folder", id = "folder:" .. guid:upper(), name = name, children = {} }
      else
        current = project_node(resolve(dir, rel), root.path)
        current.name = name
      end
      by_guid[guid:upper()] = current
      table.insert(order, current)
    elseif line:match("^EndProject%s*$") then
      current = nil
    elseif current and line:match("^%s*ProjectSection%(SolutionItems%)") then
      in_items = true
    elseif in_items and line:match("^%s*EndProjectSection") then
      in_items = false
    elseif in_items and current then
      -- "docs\README.md = docs\README.md": the path, twice.
      local item = line:match("^%s*(.-)%s*=")
      if item and item ~= "" then
        table.insert(current.children, file_node(resolve(dir, item)))
      end
    end
  end

  local parent_of = {} ---@type table<utils.solution.Node, utils.solution.Node>
  local nested = text:match("GlobalSection%(NestedProjects%)[^\n]*\n(.-)EndGlobalSection") or ""
  for child, parent in nested:gmatch("{([^}]+)}%s*=%s*{([^}]+)}") do
    local c, p = by_guid[child:upper()], by_guid[parent:upper()]
    if c and p and p.kind == "folder" then
      parent_of[c] = p
    end
  end
  for _, node in ipairs(order) do
    table.insert((parent_of[node] or root).children, node)
  end
end

--- A .slnx: <Folder Name="/a/b/"> holds its <Project> and <File> items; the name is the folder's path, so "/a/b/" sits
--- in "/a/", which exists even when only its subfolders are written.
---@param root utils.solution.Node
---@param text string
---@param dir string
local function read_slnx(root, text, dir)
  local folders = {} ---@type table<string, utils.solution.Node>

  ---@param name string "/a/b/"
  ---@return utils.solution.Node
  local function folder(name)
    if folders[name] then
      return folders[name]
    end
    local parent_name, own = name:match("^(.*/)([^/]+)/$")
    local node = { kind = "folder", id = "folder:" .. name, name = own or name, children = {} }
    folders[name] = node
    local parent = (parent_name and parent_name ~= "/") and folder(parent_name) or root
    table.insert(parent.children, node)
    return node
  end

  local current = root
  for closing, tag, attrs, self_closing in text:gmatch("<(/?)([%w_]+)([^>]-)(/?)>") do
    if tag == "Folder" then
      if closing == "/" then
        current = root
      else
        local name = attr(attrs, "Name")
        if name then
          -- "/a/b/" whatever slashes it was written with. One match: gsub("/*$", "/") also replaces the empty match
          -- after the last slash, doubling it.
          name = "/" .. vim.trim(name):match("^/*(.-)/*$") .. "/"
          local node = folder(name)
          current = self_closing == "/" and root or node
        end
      end
    elseif closing == "" and (tag == "Project" or tag == "File") then
      local rel = attr(attrs, "Path")
      if rel then
        local path = resolve(dir, rel)
        table.insert(current.children, tag == "Project" and project_node(path, root.path) or file_node(path))
      end
    end
  end
end

--- The tree of a solution (.sln, .slnx), or of a project file (any *proj) opened on its own: a solution of one project,
--- as Visual Studio opens it.
---@param path string
---@return utils.solution.Node? root, string? err
function M.read(path)
  path = vim.fs.normalize(path)
  local root = { kind = "solution", id = "solution", name = vim.fs.basename(path), path = path, children = {} }
  local kind = ext(path)
  if kind:match("proj$") then
    if not vim.uv.fs_stat(path) then
      return nil, "not found: " .. path
    end
    table.insert(root.children, project_node(path, path))
    return root
  end
  local text = read(path)
  if not text then
    return nil, "not found: " .. path
  end
  if kind == "slnx" then
    read_slnx(root, text, vim.fs.dirname(path))
  else
    read_sln(root, text, vim.fs.dirname(path))
  end
  return root
end

--- Every node of a tree, depth first, in order, the root included.
---@param root utils.solution.Node
---@return fun(): utils.solution.Node?
function M.walk(root)
  return coroutine.wrap(function()
    local function visit(node)
      coroutine.yield(node)
      for _, child in ipairs(node.children) do
        visit(child)
      end
    end
    visit(root)
  end)
end

--- The projects of a solution, in the order the tree shows them. Empty when it can't be read.
---@param path string
---@return utils.solution.Node[]
function M.projects(path)
  local root = M.read(path)
  local out = {}
  if root then
    for node in M.walk(root) do
      if node.kind == "project" then
        table.insert(out, node)
      end
    end
  end
  return out
end

-- Project items ----------------------------------------------------------------------------------------------------

-- Items in an <ItemGroup> that aren't files.
local NOT_FILES = {}
for _, tag in ipairs {
  "ProjectConfiguration",
  "ProjectReference",
  "Reference",
  "COMReference",
  "PackageReference",
  "PackageVersion",
  "FrameworkReference",
  "ProjectCapability",
  "PropertyPageSchema",
  "AvailableItemName",
  "BuildMacro",
  "Filter",
  "Analyzer",
  "InternalsVisibleTo",
  "Using",
  "SupportedPlatform",
  "WCFMetadata",
  "Service",
  "BootstrapperPackage",
} do
  NOT_FILES[tag] = true
end

-- Filters for a .vcxproj without a .vcxproj.filters: the ones, and the extension lists, Visual Studio writes into a new
-- project's .filters. Visual Studio itself shows such a project flat; the defaults are Brent's choice (spec, Data).
M.default_filters = {
  {
    name = "Source Files",
    exts = "cpp;c;cc;cxx;c++;cppm;ixx;def;odl;idl;hpj;bat;asm;asmx",
  },
  { name = "Header Files", exts = "h;hh;hpp;hxx;h++;hm;inl;inc;ipp;xsd" },
  {
    name = "Resource Files",
    exts = "rc;ico;cur;bmp;dlg;rc2;rct;bin;rgs;gif;jpg;jpeg;jpe;resx;tiff;tif;png;wav;mfcribbon-ms",
  },
}

-- What an SDK project's default globs leave out (Microsoft.NET.Sdk.DefaultItems.props: DefaultItemExcludes), and what
-- Solution Explorer doesn't show as a file of the project.
local SDK_SKIP_DIRS = { bin = true, obj = true }
local SDK_SKIP_EXTS = { user = true, sln = true, slnx = true, vssscc = true, vspscc = true }
-- A runaway scan (a project at a drive's root, a node_modules) stops here, with a note in the tree.
M.max_scan = 10000

---@class utils.solution.Item
---@field tag string ClCompile, Compile, None, ...
---@field include string as written
---@field filter? string the <Filter> child (.vcxproj.filters)
---@field link? string the Link attribute or <Link> child (C#)

--- The file items of a project or filters file: elements directly inside an <ItemGroup> with an Include. Include lists
--- (a;b) come back one item each.
---@param text string
---@return utils.solution.Item[]
local function read_items(text)
  local out = {}
  for group in text:gmatch("<ItemGroup[^>]*>(.-)</ItemGroup>") do
    local pos = 1
    while true do
      local s, e, tag, attrs, self_closing = group:find("<([%w_]+)(%s[^>]-)(/?)>", pos)
      if not s then
        break
      end
      local inner = ""
      if self_closing == "" then
        local cs, ce = group:find("</" .. tag .. "%s*>", e + 1)
        if cs then
          inner = group:sub(e + 1, cs - 1)
          e = ce
        end
      end
      pos = e + 1
      local include = attr(attrs, "Include")
      if include and not NOT_FILES[tag] then
        local filter = inner:match("<Filter>%s*(.-)%s*</Filter>")
        local link = attr(attrs, "Link") or inner:match("<Link>%s*(.-)%s*</Link>")
        for one in include:gmatch("[^;]+") do
          one = vim.trim(one)
          if one ~= "" then
            table.insert(out, { tag = tag, include = one, filter = filter and unescape(filter), link = link })
          end
        end
      end
    end
  end
  return out
end

--- The <Filter Include="a\b"> list of a .vcxproj.filters, in order.
---@param text string
---@return string[]
local function read_filters(text)
  local out = {}
  for group in text:gmatch("<ItemGroup[^>]*>(.-)</ItemGroup>") do
    for attrs in group:gmatch("<Filter(%s[^>]-)/?>") do
      local name = attr(attrs, "Include")
      if name then
        table.insert(out, name)
      end
    end
  end
  return out
end

--- Properties for $(Name): MSBuild's well-known ones, then the project's own from PropertyGroups without a Condition
--- (a configuration's values can't be chosen here). Later definitions win, as in MSBuild.
---@param project utils.solution.Node
---@param text string
---@return table<string, string>
local function properties(project, text)
  local dir = vim.fs.dirname(project.path)
  local solution_dir = vim.fs.dirname(project.solution or project.path)
  local name = vim.fs.basename(project.path):gsub("%.[^.]+$", "")
  -- Lower-case keys: MSBuild property names ignore case.
  local props = {
    msbuildprojectdirectory = dir,
    msbuildthisfiledirectory = dir .. "/",
    projectdir = dir .. "/",
    msbuildprojectname = name,
    projectname = name,
    msbuildprojectfile = vim.fs.basename(project.path),
    solutiondir = solution_dir .. "/",
  }
  for group_attrs, body in text:gmatch("<PropertyGroup([^>]*)>(.-)</PropertyGroup>") do
    if not group_attrs:find("Condition", 1, true) then
      for key, value in body:gmatch("<([%w_]+)>([^<]*)</%1>") do
        props[key:lower()] = unescape(value)
      end
    end
  end
  return props
end

--- An Include with its $(Name) properties filled in, until none is left or a pass changes nothing.
---@param include string
---@param props table<string, string>
---@return string expanded, string? warning
local function expand(include, props)
  -- MSBuild escapes reserved characters as %XX in items (%3B is ;).
  local s = include:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
  for _ = 1, 8 do
    local before = s
    s = s:gsub("%$%(([%w_]+)%)", function(name)
      return props[name:lower()]
    end)
    if s == before then
      break
    end
  end
  local macro = s:match("[$@%%]%([^)]*%)")
  if macro then
    return s, ("%s isn't defined in the project"):format(macro)
  elseif s:find("[*?]") then
    return s, "a wildcard"
  end
  return s
end

---@class utils.solution.Placed
---@field display string where the file shows, relative, with / (a filter path for .vcxproj, a folder path for C#)
---@field path? string
---@field warning? string

--- Adds nodes for `display` under `parent`, making the filter or dir nodes on the way.
---@param project utils.solution.Node
---@param containers table<string, utils.solution.Node> by lower-case display path
---@param kind "filter"|"dir"
---@param path string "a/b", the container's display path
---@return utils.solution.Node
local function container(project, containers, kind, path)
  if path == "" then
    return project
  end
  local key = path:lower()
  if containers[key] then
    return containers[key]
  end
  local parent_path, name = path:match("^(.*)/([^/]+)$")
  local parent = container(project, containers, kind, parent_path or "")
  local node = { kind = kind, id = project.id .. "|" .. kind .. ":" .. key, name = name or path, children = {} }
  containers[key] = node
  table.insert(parent.children, node)
  return node
end

--- Adds a file's node under `parent`, once per project. The id includes the project's, so a file in two projects has
--- a node in each, opened and closed apart; a file with no resolvable path is keyed by the text shown.
---@param project utils.solution.Node
---@param seen table<string, boolean>
---@param parent utils.solution.Node
---@param file utils.solution.Placed
local function add_file(project, seen, parent, file)
  local id = project.id .. "|file:" .. (file.path or file.display):lower()
  -- A file listed twice (ClCompile under two conditions) shows once, as in Visual Studio.
  if seen[id] then
    return
  end
  seen[id] = true
  table.insert(parent.children, {
    kind = "file",
    id = id,
    name = file.path and vim.fs.basename(file.display) or file.display,
    path = file.path,
    warning = file.warning,
    children = {},
  })
end

--- A file's modification time as a string, "-" when it doesn't exist, for the caches to compare. Seconds and
--- nanoseconds: a project saved twice within one second (a script, a test) must still read as changed.
---@param path string
---@return string
local function stamp(path)
  local stat = vim.uv.fs_stat(path)
  return stat and (stat.mtime.sec .. "." .. stat.mtime.nsec) or "-"
end

---@type table<string, { stamp: string, items: utils.solution.Node[] }>
local cache = {}

--- A .vcxproj: its filters from .vcxproj.filters, else the default filters by extension.
---@param project utils.solution.Node
---@param text string
---@return utils.solution.Node[]
local function vcxproj_items(project, text)
  local props = properties(project, text)
  local dir = vim.fs.dirname(project.path)
  local holder = { id = project.id, children = {} } ---@type utils.solution.Node
  local containers, seen = {}, {}

  local filters_text = read(project.path .. ".filters")
  local filter_of = {} ---@type table<string, string> lower-case include -> filter
  if filters_text then
    for _, name in ipairs(read_filters(filters_text)) do
      container(holder, containers, "filter", (name:gsub("\\", "/")))
    end
    for _, item in ipairs(read_items(filters_text)) do
      if item.filter then
        filter_of[item.include:lower()] = item.filter:gsub("\\", "/")
      end
    end
  else
    for _, f in ipairs(M.default_filters) do
      container(holder, containers, "filter", f.name)
    end
  end

  local default_of = {} ---@type table<string, string> extension -> default filter
  for _, f in ipairs(M.default_filters) do
    for e in f.exts:gmatch("[^;]+") do
      default_of[e] = f.name
    end
  end

  for _, item in ipairs(read_items(text)) do
    local expanded, warning = expand(item.include, props)
    local placed = { display = expanded, warning = warning }
    if not warning then
      placed.path = resolve(dir, expanded)
      placed.display = vim.fs.basename(placed.path)
    end
    local filter
    if filters_text then
      filter = filter_of[item.include:lower()]
    elseif not warning then
      filter = default_of[ext(expanded)]
    end
    add_file(project, seen, filter and container(holder, containers, "filter", filter) or holder, placed)
  end
  return holder.children
end

--- A C#, VB or F# project: an SDK project's folder (its default globs), plus items from outside it; an old-style
--- project's items. Each file shows at its Link, else at its path inside the project's folder, else at the top.
---@param project utils.solution.Node
---@param text string
---@return utils.solution.Node[]
local function dotnet_items(project, text)
  local props = properties(project, text)
  local dir = vim.fs.dirname(project.path)
  local holder = { id = project.id, children = {} } ---@type utils.solution.Node
  local containers, seen = {}, {}
  local sdk = text:find("<Project[^>]-%sSdk%s*=") or text:find("<Sdk%s") or text:find("<Import[^>]-%sSdk%s*=")

  ---@param placed utils.solution.Placed
  local function place(placed)
    local parent_path = placed.display:match("^(.*)/[^/]+$")
    add_file(project, seen, container(holder, containers, "dir", parent_path or ""), placed)
  end

  local files = {} ---@type utils.solution.Placed[]
  if sdk then
    local count = 0
    for name, kind in
      vim.fs.dir(dir, {
        depth = math.huge,
        -- `sub` is relative to the project's folder. bin and obj only at the top (BaseOutputPath, BaseIntermediate-
        -- OutputPath); dot folders at any depth (DefaultItemExcludes' **/.*/**). Dot files stay, as in the SDK.
        skip = function(sub)
          if vim.fs.basename(sub):sub(1, 1) == "." then
            return false
          end
          return not (not sub:find("/", 1, true) and SDK_SKIP_DIRS[sub:lower()])
        end,
      })
    do
      local e = ext(name)
      if kind == "file" and not SDK_SKIP_EXTS[e] and not e:match("proj$") then
        count = count + 1
        if count > M.max_scan then
          table.insert(files, {
            display = ("(stopped after %d files)"):format(M.max_scan),
            warning = "the project's folder holds more files than the view lists",
          })
          break
        end
        table.insert(files, { display = name, path = vim.fs.joinpath(dir, name) })
      end
    end
    table.sort(files, function(a, b)
      return a.display:lower() < b.display:lower()
    end)
  end

  for _, item in ipairs(read_items(text)) do
    local expanded, warning = expand(item.include, props)
    if warning then
      table.insert(files, { display = expanded:gsub("\\", "/"), warning = warning })
    elseif item.tag == "Folder" then
      container(holder, containers, "dir", (expanded:gsub("\\", "/"):gsub("/+$", "")))
    else
      local path = resolve(dir, expanded)
      local inside = vim.fs.relpath(dir, path)
      -- An SDK project's own folder is already listed by the scan; items there only change metadata.
      if not (sdk and inside and not item.link) then
        local display = item.link and item.link:gsub("\\", "/") or inside or vim.fs.basename(path)
        table.insert(files, { display = display, path = path })
      end
    end
  end

  for _, placed in ipairs(files) do
    place(placed)
  end
  return holder.children
end

---@type table<string, { stamp: string, text: string }>
local text_cache = {}

--- Whether a project could hold a file named `name`: its project file (or .filters) mentions the name, or, for an SDK
--- project whose files are its folder's, the file is under that folder. A cheap test before M.items, so finding the
--- current file's project reads only the likely ones; a wildcard item outside an SDK project's folder is missed.
---@param project utils.solution.Node
---@param path string absolute, normalized
---@return boolean
function M.may_contain(project, path)
  if project.type == "other" then
    return false
  end
  -- Lower case: Windows paths ignore it, and a buffer's name needn't match the project's spelling.
  if project.type ~= "cpp" and vim.fs.relpath(vim.fs.dirname(project.path):lower(), path:lower()) then
    return true
  end
  local key = project.path:lower()
  local now = stamp(project.path) .. "|" .. stamp(project.path .. ".filters")
  local hit = text_cache[key]
  if not hit or hit.stamp ~= now then
    local text = (read(project.path) or "") .. (read(project.path .. ".filters") or "")
    hit = { stamp = now, text = text:lower() }
    text_cache[key] = hit
  end
  -- The name as a whole path part: after a separator, a quote, ")" of a $(Dir) or ">" of an element, and before the
  -- end of the value. A bare find also matches x.cpp inside index.cpp, and every such project gets read.
  local name = vim.fs.basename(path):lower()
  local text, pos = hit.text, 1
  while true do
    local s, e = text:find(name, pos, true)
    if not s then
      return false
    end
    local before, after = text:sub(s - 1, s - 1), text:sub(e + 1, e + 1)
    if (s == 1 or before:match("[\\/\"'>);]")) and (after == "" or after:match("[\"'<;\r\n]")) then
      return true
    end
    pos = s + 1
  end
end

--- What a project holds, as Solution Explorer shows it: filters and files for a .vcxproj, folders and files for a C#,
--- VB or F# project, nothing for other types. Read when the view opens a project, cached while the project file (and
--- its .filters) are unchanged. An SDK project's folder is scanned every time: its files are the folder's.
---@param project utils.solution.Node
---@return utils.solution.Node[]
function M.items(project)
  if project.type == "other" then
    return {}
  end
  local key = project.path:lower()
  local sdk_like = project.type ~= "cpp"
  local now = stamp(project.path) .. "|" .. (sdk_like and "" or stamp(project.path .. ".filters"))
  local hit = cache[key]
  if hit and hit.stamp == now and not sdk_like then
    return hit.items
  end
  local text = read(project.path)
  if not text then
    return {}
  end
  local items = project.type == "cpp" and vcxproj_items(project, text) or dotnet_items(project, text)
  cache[key] = { stamp = now, items = items }
  return items
end

return M
