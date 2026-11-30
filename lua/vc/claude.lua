--- Runs Claude Code in a Neovim terminal buffer that fills the only window.
local M = {}

--- The shell command that starts Claude Code for a finder item.
--- cwd, id and notice travel as positional arguments (never interpolated), so odd paths are safe.
---@param item VC.Finder.Item
---@param here string Neovim's working directory
---@return string[] cmd
---@return string? notice shown to the user when the original folder is gone
function M.command(item, here)
	local sh = vim.o.shell
	if item.new then
		return { sh, "-c", 'cd "$1" && exec claude', "vc", here }
	end
	local row = item.row
	if row.cwd and vim.uv.fs_stat(row.cwd) then
		return { sh, "-c", 'cd "$1" && exec claude --resume "$2"', "vc", row.cwd, row.id }
	end
	local notice = ("Original folder %s is gone, continuing from %s"):format(row.cwd or "(unknown)", here)
	return { sh, "-c", 'printf "%s\\n" "$1"; exec claude --resume "$2"', "vc", notice, row.id }, notice
end

--- The environment Claude Code runs in: ours without tmux's variables. With `$TMUX` set it wraps its clipboard
--- copy in tmux's pass-through form, which a Neovim terminal buffer does not understand and prints as text.
--- Without it the copy is a plain OSC 52, which `forward_clipboard` hands on to the real terminal.
---@param environ table<string, string> the environment to start from
---@return table<string, string>
function M.environment(environ)
	local env = vim.deepcopy(environ)
	env.TMUX = nil
	env.TMUX_PANE = nil
	return env
end

--- Pass a copy Claude Code sends (OSC 52 with the clipboard target) on to the terminal Neovim runs in. A
--- terminal buffer swallows it, so without this nothing reaches the system clipboard. Queries (`?`) are
--- not forwarded: they would make the terminal answer into Claude Code's input.
---@param seq string the sequence as Neovim reports it, without the terminator
---@return boolean forwarded
function M.forward_clipboard(seq)
	local target, data = seq:match("^\27%]52;([^;]*);(.*)$")
	if not target or data == "?" or data == "" then
		return false
	end
	vim.api.nvim_ui_send(("\27]52;%s;%s\27\\"):format(target, data))
	return true
end

local forwarding = false
--- Start Claude Code in the current (only) window.
---@param item VC.Finder.Item
---@param on_exit fun(code: integer) called on the main loop when the process ends
---@return boolean started
function M.run(item, on_exit)
	if vim.fn.executable("claude") == 0 then
		vim.schedule(function()
			on_exit(127)
		end)
		return false
	end
	local cmd = M.command(item, vim.fn.getcwd())
	if not forwarding then
		forwarding = true
		vim.api.nvim_create_autocmd("TermRequest", {
			group = vim.api.nvim_create_augroup("VCClipboard", { clear = true }),
			callback = function(ev)
				M.forward_clipboard(ev.data.sequence or "")
			end,
		})
	end
	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_win_set_buf(0, buf)
	local win = vim.api.nvim_get_current_win()
	for _, opt in ipairs({ "number", "relativenumber", "list", "cursorline", "spell" }) do
		vim.api.nvim_set_option_value(opt, false, { scope = "local", win = win })
	end
	vim.api.nvim_set_option_value("signcolumn", "no", { scope = "local", win = win })
	vim.api.nvim_set_option_value("foldcolumn", "0", { scope = "local", win = win })
	vim.api.nvim_buf_call(buf, function()
		vim.fn.jobstart(cmd, {
			term = true,
			env = M.environment(vim.fn.environ()),
			clear_env = true,
			on_exit = function(_, code)
				vim.schedule(function()
					on_exit(code)
				end)
			end,
		})
	end)
	vim.cmd("startinsert")
	return true
end

return M
