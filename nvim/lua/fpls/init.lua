local M = {}

local function plugin_root()
  local source = debug.getinfo(1, 'S').source:sub(2)
  return vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(source))))
end

function M.default_server()
  local built = vim.fs.joinpath(vim.fs.dirname(plugin_root()), 'build', 'fpls')
  if vim.fn.executable(built) == 1 then
    return { built }
  end
  return { 'fpls' }
end

local function is_dir(path)
  local st = vim.uv.fs_stat(path)
  return st ~= nil and st.type == 'directory'
end

local function is_file(path)
  local st = vim.uv.fs_stat(path)
  return st ~= nil and st.type == 'file'
end

-- a name in dir regardless of case, as DOS has it
local function find_ci(dir, name)
  for n in vim.fs.dir(dir) do
    if n:lower() == name:lower() then
      return vim.fs.joinpath(dir, n)
    end
  end
end

local function find_in(dir, name)
  local bin = find_ci(dir, 'bin')
  for _, d in ipairs({ dir, bin }) do
    if d and is_dir(d) then
      local p = find_ci(d, name)
      if p and is_file(p) then
        return p
      end
    end
  end
end

local function has_fpc_units(dir)
  local units = vim.fs.joinpath(dir, 'units')
  if not is_dir(units) then
    return false
  end
  for name in vim.fs.dir(units) do
    if is_dir(vim.fs.joinpath(units, name, 'rtl')) then
      return true
    end
  end
  return false
end

-- units: <dir>/units/<target>/rtl; sources: <dir>/source, or /usr/share/fpcsrc/3.2.2 of Debian
-- (src/fpchain.pas, IsFpcDir)
local function is_fpc_dir(dir)
  local has_source = is_dir(vim.fs.joinpath(dir, 'source', 'rtl')) or is_dir('/usr/share/fpcsrc/3.2.2/rtl')
  return has_source and has_fpc_units(dir)
end

-- the same rules as the server (src/fpchain.pas): 'tp7', 'fpc' or nil
function M.toolchain_kind(path)
  if not path or path == '' then
    return nil
  end
  path = vim.fs.normalize(path)
  if is_file(path) then
    return vim.fs.basename(path):lower() == 'turbo.tpl' and 'tp7' or nil
  end
  if not is_dir(path) then
    return nil
  end
  if is_fpc_dir(path) then
    return 'fpc'
  end
  for _, name in ipairs({ 'TURBO.TPL', 'TPC.EXE', 'TURBO.EXE' }) do
    if find_in(path, name) then
      return 'tp7'
    end
  end
end

function M.default_fpc_dir()
  for _, d in ipairs({ '/usr/lib/fpc/3.2.2', '/usr/local/lib/fpc/3.2.2', '/usr/lib64/fpc/3.2.2',
    '/usr/lib/x86_64-linux-gnu/fpc/3.2.2' }) do
    if is_fpc_dir(d) then
      return d
    end
  end
end

local function inside(path, dir)
  dir = vim.fs.normalize(dir):gsub('/$', '')
  return path:sub(1, #dir + 1) == dir .. '/'
end

local root_markers = { 'TURBO.TPL', '.git' }

function M.root_of(path)
  return vim.fs.root(path, root_markers) or vim.fs.dirname(path)
end

-- the toolchain of a project: { path = ..., kind = 'tp7' | 'fpc' } (kind 'fpc' without path: the server looks for it)
function M.toolchain(root, opts)
  local tc = opts.toolchain
  if type(tc) == 'function' then
    tc = tc(root)
  end
  if tc == nil or tc == '' then
    return { kind = 'fpc' }
  end
  tc = vim.fs.normalize(vim.fn.fnamemodify(vim.fs.normalize(tc), ':p'))
  return { path = tc, kind = M.toolchain_kind(tc) or 'fpc' }
end

-- Turbo Pascal sources are cp866 + CRLF: files of a project whose toolchain is Turbo Pascal, except Free Pascal ones
function M.is_cp866(path, opts)
  local lower = path:lower()
  if lower:match('%.pp$') or lower:match('%.lpr$') then
    return false
  end
  local fpc = M.default_fpc_dir()
  if fpc and inside(path, fpc) then
    return false
  end
  if M.toolchain(M.root_of(path), opts).kind ~= 'tp7' then
    return false
  end
  local f = io.open(path, 'rb')
  if not f then
    return true
  end
  local head = f:read(8192) or ''
  f:close()
  return head:lower():find('{%$mode%s+%a') == nil
end

local function is_source(name)
  local lower = name:lower()
  return lower:match('%.pas$') or lower:match('%.pp$') or lower:match('%.lpr$') or lower:match('%.inc$')
end

function M.setup(opts)
  opts = opts or {}
  local server = opts.server or M.default_server()
  local group = vim.api.nvim_create_augroup('fpls', { clear = true })
  local sources = { '*.pas', '*.PAS', '*.pp', '*.lpr', '*.inc', '*.INC' }
  local hints = opts.inlay_hints == false and { parameters = false, constants = false, end_labels = 0 }
      or opts.inlay_hints or {}

  vim.filetype.add({ extension = { PAS = 'pascal', lpr = 'pascal', pp = 'pascal', inc = 'pascal', INC = 'pascal' } })

  -- 'fileencodings' / 'fileformats' are global: changed only while a source is read
  local saved
  vim.api.nvim_create_autocmd('BufReadPre', {
    group = group,
    pattern = sources,
    callback = function(args)
      if not M.is_cp866(vim.fs.normalize(vim.fn.fnamemodify(args.file, ':p')), opts) then
        return
      end
      saved = { vim.o.fileencodings, vim.o.fileformats }
      vim.o.fileencodings = 'cp866'
      vim.o.fileformats = 'dos,unix'
    end,
  })
  vim.api.nvim_create_autocmd('BufReadPost', {
    group = group,
    pattern = sources,
    callback = function()
      if saved then
        vim.o.fileencodings, vim.o.fileformats = saved[1], saved[2]
        saved = nil
      end
    end,
  })
  vim.api.nvim_create_autocmd('BufNewFile', {
    group = group,
    pattern = sources,
    callback = function(args)
      if not M.is_cp866(vim.fs.normalize(vim.fn.fnamemodify(args.file, ':p')), opts) then
        return
      end
      vim.bo.fileencoding = 'cp866'
      vim.bo.fileformat = 'dos'
    end,
  })

  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    pattern = 'pascal',
    callback = function(args)
      local name = vim.api.nvim_buf_get_name(args.buf)
      if not is_source(name) then
        return
      end
      local root = M.root_of(name)
      local tc = M.toolchain(root, opts)
      local libdir = tc.kind == 'fpc' and (tc.path or M.default_fpc_dir()) or nil
      vim.lsp.start({
        name = 'fpls',
        cmd = server,
        root_dir = root,
        init_options = {
          toolchain = tc.path,
          stubDir = opts.stub_dir,
          typeDiagnostics = opts.type_diagnostics ~= false,
          inlayHints = {
            parameters = hints.parameters ~= false,
            constants = hints.constants ~= false,
            endLabels = hints.end_labels == nil and 25 or (hints.end_labels or 0),
          },
        },
        -- the sources of Free Pascal opened from a project (go to definition) stay with its server
        tp7_libdir = libdir,
      }, {
        bufnr = args.buf,
        reuse_client = function(client, config)
          if client.name ~= config.name then
            return false
          end
          if client.config.root_dir == config.root_dir then
            return true
          end
          local lib = client.config.tp7_libdir
          return lib ~= nil and inside(vim.fs.normalize(name), lib)
        end,
      })
    end,
  })

  vim.api.nvim_set_hl(0, '@lsp.type.label', { link = 'Label', default = true })
  vim.api.nvim_set_hl(0, '@lsp.type.macro', { link = 'PreProc', default = true })
  vim.api.nvim_set_hl(0, '@lsp.typemod.function.defaultLibrary', { link = 'Special', default = true })
  vim.api.nvim_set_hl(0, '@lsp.typemod.type.defaultLibrary', { link = 'Type', default = true })
  vim.api.nvim_set_hl(0, 'LspInlayHint', { link = 'Comment', default = true })

  if opts.inlay_hints ~= false then
    vim.api.nvim_create_autocmd('LspAttach', {
      group = group,
      callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if client and client.name == 'fpls' and vim.lsp.inlay_hint then
          vim.lsp.inlay_hint.enable(true, { bufnr = args.buf })
        end
      end,
    })
  end

  if opts.format_on_save ~= false then
    vim.api.nvim_create_autocmd('BufWritePre', {
      group = group,
      pattern = { '*.pas', '*.PAS' },
      callback = function(args)
        -- a file with syntax errors is refused by the server; saving must still work
        pcall(vim.lsp.buf.format, { bufnr = args.buf, name = 'fpls', timeout_ms = 3000 })
      end,
    })
  end
end

return M
