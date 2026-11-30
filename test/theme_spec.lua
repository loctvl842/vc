local theme = require("vc.theme")

describe("theme palette", function()
	it("is the bundled monokai-pro theme", function()
		eq({ 252, 252, 250 }, theme.palette.fg)
		eq({ 45, 42, 46 }, theme.palette.bg)
	end)

	it("has the 16 ANSI slots, each a color of three channels", function()
		for i = 0, 15 do
			local c = theme.palette[i]
			truthy(c, "slot " .. i .. " is missing")
			eq(3, #c, "slot " .. i)
			for _, channel in ipairs(c) do
				truthy(channel >= 0 and channel <= 255, "slot " .. i .. " is out of range")
			end
		end
	end)

	it("follows the WezTerm ANSI order: black, red, green, yellow, blue, magenta, cyan, white", function()
		eq("#221f22", theme.hex(theme.palette[0]))
		eq("#ff6188", theme.hex(theme.palette[1]))
		eq("#a9dc76", theme.hex(theme.palette[2]))
		eq("#ffd866", theme.hex(theme.palette[3]))
		eq("#fc9867", theme.hex(theme.palette[4]))
		eq("#ab9df2", theme.hex(theme.palette[5]))
		eq("#78dce8", theme.hex(theme.palette[6]))
		eq("#fcfcfa", theme.hex(theme.palette[7]))
	end)

	it("keeps the bright slots the same colors except for black", function()
		eq("#403e41", theme.hex(theme.palette[8]))
		for i = 1, 7 do
			eq(theme.palette[i], theme.palette[i + 8], "slot " .. i + 8)
		end
	end)

	it("is not asked of the terminal", function()
		eq(nil, theme.refresh)
		eq(nil, theme.parse)
		eq(nil, theme.pending)
	end)
end)

describe("theme hex", function()
	it("writes a color as #rrggbb", function()
		eq("#000000", theme.hex({ 0, 0, 0 }))
		eq("#ff8000", theme.hex({ 255, 128, 0 }))
	end)
end)

describe("theme mix", function()
	it("moves a color part of the way to another", function()
		eq("#000000", theme.mix({ 0, 0, 0 }, { 255, 255, 255 }, 0))
		eq("#808080", theme.mix({ 0, 0, 0 }, { 255, 255, 255 }, 0.5))
		eq("#ffffff", theme.mix({ 0, 0, 0 }, { 255, 255, 255 }, 1))
	end)
end)

describe("theme activate", function()
	before_each(function()
		vim.o.termguicolors = false
		for i = 0, 15 do
			vim.g["terminal_color_" .. i] = nil
		end
	end)

	it("switches to true colors", function()
		theme.activate()
		eq(true, vim.o.termguicolors)
	end)

	it("gives terminal buffers the palette's 16 colors", function()
		theme.activate()
		for i = 0, 15 do
			eq(theme.hex(theme.palette[i]), vim.g["terminal_color_" .. i], "slot " .. i)
		end
	end)

	it("can run again without changing anything", function()
		theme.activate()
		theme.activate()
		eq("#ff6188", vim.g.terminal_color_1)
	end)
end)
