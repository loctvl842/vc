--- The colors VimClaude paints with: the monokai-pro palette, bundled so the look is the same in every
--- terminal and multiplexer. Nothing is asked of the terminal, so nothing can come back late or wrong.
--- The ANSI slots follow the WezTerm config this theme comes from (its `ansi` and `brights` tables).
local M = {}

---@alias VC.RGB integer[] r, g, b in 0-255
---@class VC.Palette : table<integer|string, VC.RGB>
---@field fg VC.RGB
---@field bg VC.RGB

---@param hex string "#rrggbb"
---@return VC.RGB
local function rgb(hex)
	return {
		tonumber(hex:sub(2, 3), 16),
		tonumber(hex:sub(4, 5), 16),
		tonumber(hex:sub(6, 7), 16),
	}
end

-- monokai-pro, by the names the WezTerm palette file uses.
local monokai_pro = {
	dark1 = "#221f22",
	background = "#2d2a2e",
	text = "#fcfcfa",
	accent1 = "#ff6188", -- red
	accent2 = "#fc9867", -- orange
	accent3 = "#ffd866", -- yellow
	accent4 = "#a9dc76", -- green
	accent5 = "#78dce8", -- cyan
	accent6 = "#ab9df2", -- purple
	dimmed5 = "#403e41",
}

---@return VC.Palette
local function build(p)
	local palette = { fg = rgb(p.text), bg = rgb(p.background) }
	-- Slots 0-7 and the bright 8-15 share one order: black, red, green, yellow, blue, magenta, cyan, white.
	local order = { p.dark1, p.accent1, p.accent4, p.accent3, p.accent2, p.accent6, p.accent5, p.text }
	local bright = { p.dimmed5, p.accent1, p.accent4, p.accent3, p.accent2, p.accent6, p.accent5, p.text }
	for i = 0, 7 do
		palette[i] = rgb(order[i + 1])
		palette[i + 8] = rgb(bright[i + 1])
	end
	return palette
end

---@type VC.Palette
M.palette = build(monokai_pro)

---@param c VC.RGB
---@return string
function M.hex(c)
	return ("#%02x%02x%02x"):format(c[1], c[2], c[3])
end

--- `a` moved `t` (0-1) of the way to `b`.
---@param a VC.RGB
---@param b VC.RGB
---@param t number
---@return string
function M.mix(a, b, t)
	local out = {}
	for i = 1, 3 do
		out[i] = math.floor(a[i] + (b[i] - a[i]) * t + 0.5)
	end
	return M.hex(out)
end

--- Switch to true colors and give `:terminal` buffers (Claude code) the same 16 colors.
function M.activate()
	vim.o.termguicolors = true
	for i = 0, 15 do
		vim.g["terminal_color_" .. i] = M.hex(M.palette[i])
	end
end

return M
