local M = {}

local function plugin_root()
  local source = debug.getinfo(1, 'S').source:sub(2)
  return vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(source))))
end

function M.default_server()
  local built = vim.fs.joinpath(vim.fs.dirname(plugin_root()), 'build', 'tp7ls')
  if vim.fn.executable(built) == 1 then
    return { built }
  end
  return { 'tp7ls' }
end

-- Free Pascal sources are UTF-8: a file with {$mode ...} near its top, any file when fpc_dir is set
function M.is_fpc(path, opts)
  if opts.fpc_dir then
    return true
  end
  if path:lower():match('%.pp$') or path:lower():match('%.lpr$') then
    return true
  end
  local f = io.open(path, 'rb')
  if not f then
    return false
  end
  local head = f:read(8192) or ''
  f:close()
  return head:lower():find('{%$mode%s+%a') ~= nil
end

function M.setup(opts)
  opts = opts or {}
  local server = opts.server or M.default_server()
  local group = vim.api.nvim_create_augroup('tp7', { clear = true })
  local pas = { '*.pas', '*.PAS' }
  local hints = opts.inlay_hints == false and { parameters = false, constants = false, end_labels = 0 }
    or opts.inlay_hints or {}

  vim.filetype.add({ extension = { PAS = 'pascal', lpr = 'pascal', pp = 'pascal' } })

  -- 'fileencodings' / 'fileformats' are global: changed only while a source is read
  local saved
  vim.api.nvim_create_autocmd('BufReadPre', {
    group = group,
    pattern = pas,
    callback = function(args)
      if M.is_fpc(args.file, opts) then
        return
      end
      saved = { vim.o.fileencodings, vim.o.fileformats }
      vim.o.fileencodings = 'cp866'
      vim.o.fileformats = 'dos,unix'
    end,
  })
  vim.api.nvim_create_autocmd('BufReadPost', {
    group = group,
    pattern = pas,
    callback = function()
      if saved then
        vim.o.fileencodings, vim.o.fileformats = saved[1], saved[2]
        saved = nil
      end
    end,
  })
  vim.api.nvim_create_autocmd('BufNewFile', {
    group = group,
    pattern = pas,
    callback = function(args)
      if M.is_fpc(args.file, opts) then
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
      local lower = name:lower()
      if not (lower:match('%.pas$') or lower:match('%.pp$') or lower:match('%.lpr$')) then
        return
      end
      local root = vim.fs.root(args.buf, { 'TURBO.TPL', '.git' }) or vim.fs.dirname(name)
      local init = {
        tp7Dir = opts.tp7_dir,
        stubDir = opts.stub_dir,
        typeDiagnostics = opts.type_diagnostics ~= false,
        inlayHints = {
          parameters = hints.parameters ~= false,
          constants = hints.constants ~= false,
          endLabels = hints.end_labels == nil and 25 or (hints.end_labels or 0),
        },
      }
      if opts.fpc_dir == false then
        init.fpcDir = ''
      elseif opts.fpc_dir then
        init.fpcDir = opts.fpc_dir
      end
      vim.lsp.start({
        name = 'tp7ls',
        cmd = server,
        root_dir = root,
        init_options = init,
      }, { bufnr = args.buf })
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
        if client and client.name == 'tp7ls' and vim.lsp.inlay_hint then
          vim.lsp.inlay_hint.enable(true, { bufnr = args.buf })
        end
      end,
    })
  end

  if opts.format_on_save ~= false then
    vim.api.nvim_create_autocmd('BufWritePre', {
      group = group,
      pattern = pas,
      callback = function(args)
        -- a file with syntax errors is refused by the server; saving must still work
        pcall(vim.lsp.buf.format, { bufnr = args.buf, name = 'tp7ls', timeout_ms = 3000 })
      end,
    })
  end
end

return M
