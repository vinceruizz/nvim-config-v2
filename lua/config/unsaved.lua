local M = {}

function M.list()
    return vim.tbl_filter(function(buf)
        return vim.bo[buf.bufnr].buftype == ""
    end, vim.fn.getbufinfo({ buflisted = 1, bufmodified = 1 }))
end

function M.open()
    local buffers = M.list()
    if #buffers == 0 then
        vim.notify("All files are saved.", vim.log.levels.INFO)
        return
    end
    local opts = require("telescope.themes").get_dropdown({
        prompt_title = "Unsaved Files",
        previewer = false,
        initial_mode = "normal",
    })
    require("telescope.pickers").new(opts, {
        finder = require("telescope.finders").new_table({
            results = buffers,
            entry_maker = function(buf)
                local name = buf.name ~= "" and vim.fn.fnamemodify(buf.name, ":~:.") or "[No Name]"
                return {
                    value = buf.bufnr, bufnr = buf.bufnr, filename = buf.name,
                    display = string.format("[%d] %s", buf.bufnr, name), ordinal = name,
                }
            end,
        }),
        sorter = require("telescope.config").values.generic_sorter(opts),
    }):find()
end

return M
