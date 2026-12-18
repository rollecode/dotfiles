-- Update plugins once per Neovim version, before they load.
-- New Neovim releases remove APIs that old plugin commits still call.
local M = {}

local GUARD = 'NVIM_PLUGIN_SYNC'
local STAMP_PATH = vim.fn.stdpath('state') .. '/plugins-synced-for'

local function read_stamp()
  local file = io.open(STAMP_PATH)
  if not file then
    return nil
  end

  local text = file:read('*a')
  file:close()
  return text
end

local function write_stamp(version)
  local file = io.open(STAMP_PATH, 'w')
  if not file then
    return
  end

  file:write(version)
  file:close()
end

function M.run()
  if vim.env[GUARD] then
    return
  end

  local current = tostring(vim.version())
  if read_stamp() == current then
    return
  end

  vim.api.nvim_echo({ { 'Neovim ' .. current .. ': updating plugins...' } }, false, {})
  vim.cmd.redraw()

  local result = vim.system(
    { vim.v.progpath, '--headless', '+Lazy! update', '+qa' },
    { env = { [GUARD] = '1' }, text = true }
  ):wait()

  if result.code ~= 0 then
    vim.notify('Plugin update failed, retrying next start', vim.log.levels.WARN)
    return
  end

  write_stamp(current)
end

return M
