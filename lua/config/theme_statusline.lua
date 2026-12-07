local M = {}

function M.filename()
    local buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].filetype == "NvimTree" then
        local win = require("config.explorer").editor_window()
        if not win then return "" end
        buf = vim.api.nvim_win_get_buf(win)
    end
    local path = vim.api.nvim_buf_get_name(buf)
    local name = path ~= "" and vim.fn.fnamemodify(path, ":t") or "[No Name]"
    name = name:gsub("%%", "%%%%"):gsub("%c", " ")
    if vim.bo[buf].modified then name = name .. " [+]" end
    if vim.bo[buf].readonly then name = name .. " [-]" end
    return name
end

function M.unsaved_files()
    local files = {}
    for _, buf in ipairs(require("config.unsaved").list()) do
        local name = buf.name ~= "" and vim.fn.fnamemodify(buf.name, ":t") or ("[No Name " .. buf.bufnr .. "]")
        files[#files + 1] = name
    end
    if #files == 0 then return "" end
    if vim.o.columns < 100 then return "Unsaved: " .. #files end
    local names = {}
    for i = 1, math.min(3, #files) do
        local name = files[i]
        if vim.fn.strchars(name) > 24 then name = vim.fn.strcharpart(name, 0, 21) .. "..." end
        -- Filenames are text, not statusline formatting directives.
        names[#names + 1] = name:gsub("%%", "%%%%"):gsub("%c", " ")
    end
    if #files > 3 then names[#names + 1] = "+" .. (#files - 3) .. " more" end
    return "Unsaved (" .. #files .. "): " .. table.concat(names, ", ")
end

function M.setup()
    local current = require("config.theme").get()
    if not current.palette then return end
    local p, c = current.palette, current.palette.colors
    local git = require("config.project_git")
    git.setup()
    local theme = {}
    for mode, color in pairs({ normal = c.accent, insert = c.green, visual = c.purple, replace = c.orange, command = c.amber }) do
        theme[mode] = {
            a = { fg = c.bg, bg = color, gui = "bold" },
            b = { fg = c.fg, bg = c.surface }, c = { fg = c.fg, bg = c.surface },
        }
    end
    theme.inactive = { a = { fg = c.muted, bg = c.surface }, b = { fg = c.muted, bg = c.surface }, c = { fg = c.muted, bg = c.surface } }
    require("lualine").setup({
        options = { theme = theme, icons_enabled = not p.retro, component_separators = "", section_separators = "", globalstatus = true },
        sections = {
            lualine_a = { { "mode", separator = p.retro and "" or { left = "" }, padding = 1,
                fmt = function(mode) return p.retro and ("[ " .. mode .. " ]") or mode end } },
            lualine_b = { { git.branch, icon = not p.retro and "" or nil } }, lualine_c = {
                M.filename,
                { M.unsaved_files, color = { fg = c.amber, gui = "bold" } },
            },
            lualine_x = { "diagnostics", "filetype" }, lualine_y = { "progress" },
            lualine_z = { { "location", separator = p.retro and "" or { right = "" }, padding = 1,
                color = { fg = c.bg, bg = c.amber, gui = "bold" } } },
        },
        inactive_sections = {
            lualine_a = {}, lualine_b = {}, lualine_c = { "filename" },
            lualine_x = { "location" }, lualine_y = {}, lualine_z = {},
        },
    })
    require("lualine").refresh()
end

return M
