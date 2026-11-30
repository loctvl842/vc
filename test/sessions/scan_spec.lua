local F = require("test.sessions.fixtures")
local scan = require("vc.sessions.scan")

local function row(store, name)
	local path = store.proj .. name .. ".jsonl"
	return scan.scan_file(path, vim.uv.fs_stat(path))
end

describe("scan", function()
	local store = F.store()

	it("uses the last ai-title, project from cwd, full-conversation count", function()
		local r = row(store, "titled")
		eq("Fix flaky login test v2", r.title)
		eq("api-server", r.project)
		eq(store.alive, r.cwd)
		eq(4, r.msg_count) -- user, assistant, tool_result, assistant
		eq(scan.parse_ts("2026-11-26T10:05:00.000Z"), r.last_ts)
		eq("titled", r.id)
	end)

	it("falls back to the first prompt, stripped and one line", function()
		local r = row(store, "untitled")
		eq("hello world", r.title)
		eq("proto", r.project)
	end)

	it("lists an empty file as a session with the dir name as project", function()
		local r = row(store, "empty")
		eq("(session)", r.title)
		eq(0, r.msg_count)
		eq("-proj-a", r.project)
		eq(r.mtime, r.last_ts)
	end)

	it("skips corrupt lines", function()
		local r = row(store, "corrupt")
		eq("only prompt", r.title)
	end)

	it("has no recap unless Claude Code wrote one", function()
		eq(nil, row(store, "titled").recap)
	end)

	describe("recap", function()
		local function scan_lines(lines)
			local path = tmpdir() .. "/s.jsonl"
			write_file(path, lines)
			return scan.scan_file(path, vim.uv.fs_stat(path))
		end

		it("reads the output of /recap, latest wins, on one line", function()
			local r = scan_lines({
				F.user("hi", "2026-11-26T10:00:00.000Z", "/w"),
				F.recap_command("old recap"),
				F.recap_command("You are fixing the\nlogin test.   Next: push."),
			})
			eq("You are fixing the login test. Next: push.", r.recap)
		end)

		it("reads the automatic away_summary and drops the settings hint", function()
			local r = scan_lines({
				F.user("hi", "2026-11-26T10:00:00.000Z", "/w"),
				F.system("away_summary", "Pushing main next. (disable recaps in /config)"),
			})
			eq("Pushing main next.", r.recap)
		end)

		it("ignores the output of other local commands", function()
			local r = scan_lines({
				F.user("hi", "2026-11-26T10:00:00.000Z", "/w"),
				F.system("local_command", "<local-command-stdout>Resume cancelled</local-command-stdout>", {
					commandRun = { command = "resume", args = "" },
				}),
				F.recap_command(""),
			})
			eq(nil, r.recap)
		end)
	end)

	describe("last message, branch and PR", function()
		local function scan_lines(lines)
			local path = tmpdir() .. "/s.jsonl"
			write_file(path, lines)
			return scan.scan_file(path, vim.uv.fs_stat(path))
		end
		local T = "2026-11-26T10:00:00.000Z"
		local function user(text, extra)
			return F.user(text, T, "/w", extra)
		end

		it("is the latest message the user wrote, in full, on one line", function()
			local r = scan_lines({
				F.title("Titled"),
				user("first thing"),
				F.assistant({ { type = "text", text = "ok" } }, T, "/w"),
				user("then   this\nand that"),
				F.tool_result(T, "/w"),
			})
			eq("then this and that", r.last_prompt)
		end)

		it("is nil when it would only repeat the title", function()
			local r = scan_lines({ user("only message"), F.assistant({ { type = "text", text = "ok" } }, T, "/w") })
			eq("only message", r.title)
			eq(nil, r.last_prompt)
		end)

		it("skips bare commands, compaction summaries and interruptions", function()
			local r = scan_lines({
				F.title("Titled"),
				user("the real one"),
				F.command("clear", "", T, "/w"),
				user("This session is being continued from a previous conversation.", { isCompactSummary = true }),
				user("[Request interrupted by user]"),
			})
			eq("the real one", r.last_prompt)
		end)

		it("skips a built-in command stored as plain text, but not a path or a command with arguments", function()
			eq("the real one", scan_lines({ F.title("T"), user("the real one"), user("/compact") }).last_prompt)
			eq("/etc/hosts", scan_lines({ F.title("T"), user("hi"), user("/etc/hosts") }).last_prompt)
			eq(
				"/compact keep the tests",
				scan_lines({ F.title("T"), user("hi"), user("/compact keep the tests") }).last_prompt
			)
		end)

		it("keeps a message that only looks like a command because of a stray character", function()
			eq("/a%b", scan_lines({ F.title("T"), user("hi"), user("/a%b") }).last_prompt)
		end)

		it("counts a command with arguments as the arguments", function()
			local r =
				scan_lines({ F.title("Titled"), user("hello"), F.command("pm-spec", "Improve the  preview", T, "/w") })
			eq("Improve the preview", r.last_prompt)
		end)

		it("ends with an ellipsis when over 2000 characters", function()
			local r = scan_lines({ F.title("Titled"), user(string.rep("a", 2500)) })
			eq(2000, vim.fn.strchars(r.last_prompt))
			eq("…", vim.fn.strcharpart(r.last_prompt, 1999, 1))
		end)

		it("takes the branch of the last message, and none when detached", function()
			eq("feat/x", scan_lines({ user("a", { gitBranch = "main" }), user("b", { gitBranch = "feat/x" }) }).branch)
			eq(nil, scan_lines({ user("a", { gitBranch = "HEAD" }) }).branch)
			eq(nil, scan_lines({ user("a") }).branch)
		end)

		it("takes the latest pull request number", function()
			eq(8, scan_lines({ user("a"), F.pr_link(3), F.pr_link(8) }).pr)
			eq(nil, scan_lines({ user("a") }).pr)
		end)
	end)

	it("parses timestamps as UTC epoch", function()
		eq(0, scan.parse_ts("1970-01-01T00:00:00Z"))
		eq(1767225600, scan.parse_ts("2026-01-01T00:00:00.000Z"))
		eq(nil, scan.parse_ts("nope"))
	end)
end)

describe("scan title and folder", function()
	local T = "2026-11-26T10:00:00.000Z"
	local function parse(dir, lines)
		return scan.parse(table.concat(lines, "\n"), { path = "/store/" .. dir .. "/s.jsonl", size = 1, mtime = 1 })
	end
	local function custom(t)
		return vim.json.encode({ type = "custom-title", customTitle = t, sessionId = "s" })
	end
	local function last_prompt(t)
		return vim.json.encode({ type = "last-prompt", lastPrompt = t, sessionId = "s" })
	end

	describe("title", function()
		it("is the name the user gave the session, over everything else", function()
			local r =
				parse("-w", { F.user("first", T, "/w"), F.title("AI title"), custom("My name"), last_prompt("last") })
			eq("My name", r.title)
		end)

		it("is the AI title when the user gave no name", function()
			local r = parse("-w", { F.user("first", T, "/w"), F.title("AI title"), last_prompt("last") })
			eq("AI title", r.title)
		end)

		it("is the last message Claude Code recorded when there is no name or AI title", function()
			local r = parse("-w", { F.user("first", T, "/w"), last_prompt("what  next\nplease ") })
			eq("what next please", r.title)
		end)

		it("cuts the recorded message at 120 characters", function()
			local r = parse("-w", { F.user("first", T, "/w"), last_prompt(string.rep("x", 300)) })
			eq(120, vim.fn.strchars(r.title))
		end)

		it("is the first message when nothing was recorded", function()
			eq("first", parse("-w", { F.user("first", T, "/w") }).title)
		end)

		it("is (session) when there is nothing to name it by", function()
			eq("(session)", parse("-w", {}).title)
		end)

		it("ignores an empty name or recorded message", function()
			local r = parse("-w", { F.user("first", T, "/w"), F.title("AI title"), custom(""), last_prompt("") })
			eq("AI title", r.title)
		end)

		it("takes the latest name when it was changed", function()
			eq("Second", parse("-w", { F.user("first", T, "/w"), custom("First"), custom("Second") }).title)
		end)
	end)

	describe("folder", function()
		it("is the folder of the first message when the session never moved", function()
			local r = parse("-work-api", { F.user("a", T, "/work/api"), F.user("b", T, "/work/api") })
			eq("/work/api", r.cwd)
			eq("api", r.project)
		end)

		it("is the folder Claude Code filed the session under, when it moved to another", function()
			local lines = { F.user("a", T, "/work/api"), F.user("b", T, "/work/other"), F.user("c", T, "/work/other") }
			local r = parse("-work-other", lines)
			eq("/work/other", r.cwd)
			eq("other", r.project)
		end)

		it("is found even when it is not the first folder, nor the last", function()
			local lines = { F.user("a", T, "/one"), F.user("b", T, "/work/home"), F.user("c", T, "/three") }
			eq("/work/home", parse("-work-home", lines).cwd)
		end)

		it("matches a folder whose name has dots, spaces and underscores", function()
			local path = "/Users/me/my_proj.v2 x"
			local r = parse("-Users-me-my-proj-v2-x", { F.user("a", T, "/elsewhere"), F.user("b", T, path) })
			eq(path, r.cwd)
		end)

		it("falls back to the first folder when none matches the transcript's directory", function()
			local lines = { F.user("a", T, "/one"), F.user("b", T, "/two") }
			eq("/one", parse("-unrelated", lines).cwd)
		end)

		it("is nil for a session with no messages, and the project is the directory name", function()
			local r = parse("-proj-a", {})
			eq(nil, r.cwd)
			eq("-proj-a", r.project)
		end)
	end)
end)
