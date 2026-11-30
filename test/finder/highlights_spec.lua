local Finder = require("vc.finder")
local highlights = require("vc.finder.highlights")
local theme = require("vc.theme")

local function hl(name)
	return vim.api.nvim_get_hl(0, { name = "VCFinder" .. name, link = false })
end

--- "#rrggbb" as the number Neovim reports.
local function num(hex)
	return tonumber(hex:sub(2), 16)
end

local p = theme.palette
local RED, GREEN, YELLOW, BLUE, MAGENTA, CYAN = 1, 2, 3, 4, 5, 6

describe("finder highlights", function()
	before_each(function()
		highlights.setup()
	end)

	it("leaves the surface to the terminal", function()
		eq(nil, hl("Normal").bg)
		eq(nil, hl("Normal").fg)
		eq(nil, hl("Border").bg)
		eq(nil, vim.api.nvim_get_hl(0, { name = "Normal" }).bg)
	end)

	it("paints in true colors, with the palette's terminal colors", function()
		eq(true, vim.o.termguicolors)
		eq(theme.hex(p[RED]), vim.g.terminal_color_1)
	end)

	it("takes accent colors from the palette", function()
		eq(num(theme.hex(p[YELLOW])), hl("PreviewTitle").fg)
		eq(true, hl("PreviewTitle").bold)
		eq(num(theme.hex(p[RED])), hl("ListGone").fg)
		eq(num(theme.hex(p[GREEN])), hl("ListNew").fg)
	end)

	it("blends the dim text and the selected row from the page colors", function()
		eq(num(theme.mix(p.bg, p.fg, 0.5)), hl("ListDim").fg)
		eq(num(theme.mix(p.bg, p.fg, 0.08)), hl("ListCursorLine").bg)
		eq(num(theme.mix(p.bg, p.fg, 0.3)), hl("Border").fg)
	end)

	it("shows the recap and the last message dim and italic, the labels dim only", function()
		local dim = hl("ListDim").fg
		for _, name in ipairs({ "ListRecap", "ListPrompt" }) do
			eq(dim, hl(name).fg, name)
			eq(true, hl(name).italic, name)
		end
		eq(dim, hl("ListLabel").fg)
		eq(nil, hl("ListLabel").italic)
	end)

	it("never links to a default-scheme group", function()
		for _, name in ipairs(vim.fn.getcompletion("VCFinder", "highlight")) do
			eq(nil, vim.api.nvim_get_hl(0, { name = name }).link, name .. " is a link")
		end
	end)

	it("defines the conversation groups", function()
		for _, name in ipairs({
			"PreviewMeta",
			"PreviewPrompt",
			"PreviewBand",
			"PreviewDot",
			"PreviewToolName",
			"PreviewToolArgs",
			"PreviewResult",
			"PreviewError",
			"PreviewThinking",
			"PreviewFold",
			"PreviewBold",
			"PreviewItalic",
			"PreviewStrike",
			"PreviewLink",
			"PreviewCode",
			"PreviewQuote",
			"PreviewQuoteBar",
			"PreviewHeading",
			"PreviewHeading1",
			"PreviewCodeLang",
			"PreviewCodeKeyword",
			"PreviewCodeString",
			"PreviewCodeNumber",
			"PreviewCodeComment",
			"PreviewCodeFunction",
			"PreviewCodeType",
			"PreviewDiffAdd",
			"PreviewDiffAddSign",
			"PreviewDiffDelete",
			"PreviewDiffDeleteSign",
		}) do
			truthy(next(hl(name)) ~= nil, name .. " is not defined")
		end
		eq(true, hl("PreviewBold").bold)
		eq(true, hl("PreviewItalic").italic)
	end)

	it("colors the code groups from the palette's ANSI slots", function()
		eq(num(theme.hex(p[GREEN])), hl("PreviewCodeString").fg)
		eq(num(theme.hex(p[MAGENTA])), hl("PreviewCodeKeyword").fg)
		eq(num(theme.hex(p[BLUE])), hl("PreviewCodeFunction").fg)
		eq(num(theme.hex(p[CYAN])), hl("PreviewCodeType").fg)
		eq(num(theme.hex(p[BLUE])), hl("PreviewLink").fg)
	end)

	it("keeps inline code the one fixed color Claude Code uses", function()
		eq(num("#b1b9f9"), hl("PreviewCode").fg)
	end)

	it("blends the diff bands from the palette's green and red", function()
		eq(num(theme.mix(p.bg, p[GREEN], 0.15)), hl("PreviewDiffAdd").bg)
		eq(num(theme.mix(p.bg, p[RED], 0.15)), hl("PreviewDiffDelete").bg)
		eq(num(theme.mix(p.bg, p[GREEN], 0.6)), hl("PreviewDiffAddSign").fg)
		eq(num(theme.mix(p.bg, p[RED], 0.6)), hl("PreviewDiffDeleteSign").fg)
		eq(true, hl("PreviewDiffAddSign").bold)
	end)

	it("does not depend on the terminal's light or dark setting", function()
		vim.o.background = "dark"
		highlights.apply()
		local dark = hl("ListCursorLine").bg
		vim.o.background = "light"
		highlights.apply()
		eq(dark, hl("ListCursorLine").bg)
		vim.o.background = "dark"
	end)

	it("does not listen for the terminal's theme any more", function()
		eq(false, (pcall(vim.api.nvim_get_autocmds, { group = "VCFinderHighlights" })))
	end)

	it("can be applied again without touching an open finder", function()
		local session = Finder.open({ cwd = "/work/here", on_confirm = function() end, on_exit = function() end })
		local buf = session.view.input.buf
		vim.api.nvim_buf_set_lines(buf, 0, 1, false, { " login" })
		highlights.apply()
		eq(" login", vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1])
		session:close()
	end)
end)
