local F = require("test.sessions.fixtures")
local vc = require("vc")
local claude = require("vc.claude")

local function press(role, key)
	local session = require("vc.finder").current()
	local lhs = vim.api.nvim_replace_termcodes(key, true, true, true)
	for _, mode in ipairs({ "i", "n" }) do
		for _, m in ipairs(vim.api.nvim_buf_get_keymap(session.view[role].buf, mode)) do
			if vim.api.nvim_replace_termcodes(m.lhs, true, true, true) == lhs then
				return m.callback()
			end
		end
	end
	error("no mapping " .. key)
end

local function normal_wins()
	return vim.tbl_filter(function(w)
		return vim.api.nvim_win_get_config(w).relative == ""
	end, vim.api.nvim_list_wins())
end

describe("command", function()
	local store = F.store()
	local function item_for(row)
		return { row = row }
	end
	it("resumes in the session's folder, args passed positionally", function()
		local cmd, notice = claude.command(item_for({ id = "abc", cwd = store.alive }), "/here")
		eq({ vim.o.shell, "-c", 'cd "$1" && exec claude --resume "$2"', "vc", store.alive, "abc" }, cmd)
		eq(nil, notice)
	end)
	it("new session starts in Neovim's directory", function()
		local cmd = claude.command({ new = true }, "/here")
		eq({ vim.o.shell, "-c", 'cd "$1" && exec claude', "vc", "/here" }, cmd)
	end)
	it("a gone folder continues from here with a notice line", function()
		local cmd, notice = claude.command(item_for({ id = "abc", cwd = "/no/such/dir" }), "/here")
		eq("Original folder /no/such/dir is gone, continuing from /here", notice)
		eq({ "vc", notice, "abc" }, vim.list_slice(cmd, 4, 6))
	end)
end)

describe("environment", function()
	it("drops tmux's variables and keeps everything else", function()
		local env = claude.environment({
			TMUX = "/tmp/tmux-501/default,123,0",
			TMUX_PANE = "%3",
			PATH = "/usr/bin",
			HOME = "/home/me",
		})
		eq(nil, env.TMUX)
		eq(nil, env.TMUX_PANE)
		eq("/usr/bin", env.PATH)
		eq("/home/me", env.HOME)
	end)

	it("leaves the environment it was given as it was", function()
		local given = { TMUX = "x", PATH = "/usr/bin" }
		claude.environment(given)
		eq({ TMUX = "x", PATH = "/usr/bin" }, given)
	end)

	it("is the same when tmux is not in use", function()
		eq({ PATH = "/usr/bin" }, claude.environment({ PATH = "/usr/bin" }))
	end)
end)

describe("clipboard forwarding", function()
	local sent, real
	before_each(function()
		sent, real = {}, vim.api.nvim_ui_send
		vim.api.nvim_ui_send = function(data)
			sent[#sent + 1] = data
		end
	end)
	local function restore()
		vim.api.nvim_ui_send = real
	end

	it("hands a copy on to the terminal, ended with a string terminator", function()
		local forwarded = claude.forward_clipboard("\27]52;c;SGVsbG8=")
		restore()
		eq(true, forwarded)
		eq({ "\27]52;c;SGVsbG8=\27\\" }, sent)
	end)

	it("keeps the target the program asked for", function()
		claude.forward_clipboard("\27]52;p;SGVsbG8=")
		claude.forward_clipboard("\27]52;;SGVsbG8=")
		restore()
		eq({ "\27]52;p;SGVsbG8=\27\\", "\27]52;;SGVsbG8=\27\\" }, sent)
	end)

	it("does not forward a query, which would make the terminal answer into Claude Code", function()
		local forwarded = claude.forward_clipboard("\27]52;c;?")
		restore()
		eq(false, forwarded)
		eq({}, sent)
	end)

	it("does not forward an empty copy", function()
		local forwarded = claude.forward_clipboard("\27]52;c;")
		restore()
		eq(false, forwarded)
		eq({}, sent)
	end)

	it("ignores any other sequence", function()
		for _, seq in ipairs({ "\27]7;file:///tmp", "\27]0;title", "", "plain text", "\27]52;c" }) do
			eq(false, claude.forward_clipboard(seq), seq)
		end
		restore()
		eq({}, sent)
	end)
end)

describe("loop", function()
	it("finder -> claude -> finder, one window while Claude Code runs", function()
		local store = F.store()
		-- a fake `claude` that records how it was started and quits when it reads a line
		local bin = tmpdir()
		local out = bin .. "/out.txt"
		write_file(bin .. "/claude", '#!/bin/sh\necho "$PWD|$*" > ' .. out .. "\nread line\nexit 0\n")
		vim.fn.system({ "chmod", "+x", bin .. "/claude" })
		local old_path = vim.env.PATH
		vim.env.PATH = bin .. ":" .. old_path

		vc.start({ index = { root = store.root, cache_path = tmpdir() .. "/idx.json" } })
		local finder = require("vc.finder")
		wait(function()
			return finder.current() and #finder.current().query.matched > 1
		end)
		eq(1, #normal_wins())

		local picked
		for i, item in ipairs(finder.current().query.matched) do
			if item.row and item.row.id == "titled" then
				picked = item.row
				require("vc.finder.ui").list.set_cursor(finder.current().view.list, i)
			end
		end
		press("input", "<CR>")
		wait(function()
			return finder.current() == nil and vim.fn.filereadable(out) == 1
		end)
		eq(1, #vim.api.nvim_list_wins())
		eq(vim.fn.resolve(picked.cwd), vim.fn.resolve(vim.fn.readfile(out)[1]:match("^(.-)|")))
		truthy(vim.fn.readfile(out)[1]:find("--resume " .. picked.id, 1, true))

		-- let the fake claude exit
		vim.fn.chansend(vim.bo.channel, "go\n")
		wait(function()
			return finder.current() ~= nil
		end, 5000)
		eq(1, #normal_wins())
		finder.close()
		vim.env.PATH = old_path
	end)

	it("starts Claude Code without tmux's variables, and with the rest of the environment", function()
		local bin = tmpdir()
		local out = bin .. "/env.txt"
		write_file(
			bin .. "/claude",
			'#!/bin/sh\necho "tmux=[$TMUX] pane=[$TMUX_PANE] keep=[$VC_KEEP]" > ' .. out .. "\nexit 0\n"
		)
		vim.fn.system({ "chmod", "+x", bin .. "/claude" })
		local old_path, old_tmux, old_pane = vim.env.PATH, vim.env.TMUX, vim.env.TMUX_PANE
		vim.env.PATH = bin .. ":" .. old_path
		vim.env.TMUX, vim.env.TMUX_PANE, vim.env.VC_KEEP = "/tmp/tmux-501/default,1,0", "%1", "yes"

		local exited
		claude.run({ new = true }, function(code)
			exited = code
		end)
		wait(function()
			return exited ~= nil and vim.fn.filereadable(out) == 1
		end, 5000)
		eq("tmux=[] pane=[] keep=[yes]", vim.fn.readfile(out)[1])
		eq(1, #vim.api.nvim_get_autocmds({ group = "VCClipboard", event = "TermRequest" }))

		vim.env.PATH, vim.env.TMUX, vim.env.TMUX_PANE, vim.env.VC_KEEP = old_path, old_tmux, old_pane, nil
	end)
end)
