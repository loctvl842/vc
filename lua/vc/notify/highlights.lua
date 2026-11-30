--- Highlight groups for the notification cards (`VCNotify*`) and the toasts (`VCToast*`), blended from the
--- bundled palette like the finder's.
local theme = require("vc.theme")

local M = {}

-- ANSI slots by role.
local RED, YELLOW, BLUE, CYAN = 1, 3, 4, 6
local NONE = "NONE"

--- Highlight attributes per group, blended from the bundled palette.
local function groups()
	local p = theme.palette
	local card = theme.mix(p.bg, p.fg, 0.08)
	local function level(slot)
		return { fg = theme.hex(p[slot]), bg = card, bold = true }
	end
	local function color(slot)
		return { fg = theme.hex(p[slot]) }
	end
	return {
		ToastNormal = { fg = NONE, bg = NONE },
		ToastBody = { fg = theme.mix(p.bg, p.fg, 0.5) },
		ToastTitleERROR = color(RED),
		ToastTitleWARN = color(YELLOW),
		ToastTitleINFO = color(BLUE),
		ToastTitleDEBUG = color(CYAN),
		ToastTitleTRACE = { fg = theme.mix(p.bg, p.fg, 0.5) },
		ToastCount = { fg = theme.hex(p[YELLOW]), bold = true },
		Normal = { fg = theme.mix(p.bg, p.fg, 0.75), bg = card },
		Border = { fg = theme.hex(p.bg), bg = card },
		ERROR = level(RED),
		WARN = level(YELLOW),
		INFO = level(BLUE),
		DEBUG = level(CYAN),
		TRACE = { fg = theme.mix(p.bg, p.fg, 0.5), bg = card },
	}
end

--- Define every group. Not `default`, so it can run again.
function M.apply()
	theme.activate()
	for name, spec in pairs(groups()) do
		-- `Toast*` keys are toast groups; the rest belong to the cards.
		vim.api.nvim_set_hl(0, (name:find("^Toast") and "VC" or "VCNotify") .. name, spec)
	end
end

function M.setup()
	M.apply()
end

return M
