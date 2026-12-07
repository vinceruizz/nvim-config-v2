local M = {}
local branch, directory = "", nil
local generation = 0

local function redraw()
    if package.loaded.lualine then
        require("lualine").refresh({ place = { "statusline" } })
    end
end

function M.branch()
    return branch:gsub("%%", "%%%%")
end

function M.refresh()
    local cwd = require("config.explorer").project_directory()
    generation = generation + 1
    local request = generation
    if directory ~= cwd then
        directory, branch = cwd, ""
        redraw()
    end
    if vim.fn.executable("git") ~= 1 then
        branch = ""
        redraw()
        return
    end
    local function finish(result)
        vim.schedule(function()
            if request ~= generation then return end
            branch = result.code == 0 and vim.trim(result.stdout or "") or ""
            redraw()
        end)
    end
    -- symbolic-ref also works for a new repository with no commits yet.
    vim.system({ "git", "-C", cwd, "symbolic-ref", "--quiet", "--short", "HEAD" }, { text = true }, function(result)
        if request ~= generation then return end
        if result.code == 0 then
            finish(result)
        else
            -- Detached HEAD shows its short commit ID; non-repos show nothing.
            vim.system({ "git", "-C", cwd, "rev-parse", "--short", "HEAD" }, { text = true }, finish)
        end
    end)
end

function M.setup()
    local group = vim.api.nvim_create_augroup("ProjectGitStatus", { clear = true })
    local queued = false
    vim.api.nvim_create_autocmd({ "DirChanged", "BufEnter", "WinEnter", "FocusGained", "TermLeave", "BufWritePost" }, {
        group = group,
        callback = function()
            if queued then return end
            queued = true
            -- Let nvim-tree finish updating its root after DirChanged.
            vim.schedule(function()
                queued = false
                M.refresh()
            end)
        end,
    })
    M.refresh()
end

return M
