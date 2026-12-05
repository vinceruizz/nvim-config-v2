local closing_tags = { start_tag = "end_tag", jsx_opening_element = "jsx_closing_element" }
local tag_filetypes = { "html", "javascript", "javascriptreact", "typescriptreact" }

local function between_tags(opts)
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    row = row - 1
    local ok, parser = pcall(vim.treesitter.get_parser, opts.bufnr)
    if not ok or not parser then return false end
    parser:parse({ row, row + 1 })

    local opening = vim.treesitter.get_node({ bufnr = opts.bufnr, pos = { row, col - 1 } })
    local closing = vim.treesitter.get_node({ bufnr = opts.bufnr, pos = { row, col + 1 } })
    return opening and closing and closing_tags[opening:type()] == closing:type()
        and opening:parent() == closing:parent()
end

local function protect_tag_completion(bufnr)
    if not vim.tbl_contains(tag_filetypes, vim.bo[bufnr].filetype) then return end
    local desc = "Finish tag and close completion menu"
    local mapping = vim.iter(vim.api.nvim_buf_get_keymap(bufnr, "i")):find(function(map)
        return map.lhs == ">" and map.callback and map.desc ~= desc
    end)
    if not mapping then return end

    local close_tag = "<Plug>(ConfigAutotagClose)"
    vim.keymap.set("i", close_tag, mapping.callback, { buffer = bufnr, silent = true })
    vim.keymap.set("i", ">", function()
        -- Autotag edits the buffer directly. Dismissing completion afterward
        -- can restore text from before that edit and remove the inserted >.
        return (vim.fn.pumvisible() == 1 and "<C-e>" or "") .. close_tag
    end, { buffer = bufnr, expr = true, silent = true, desc = desc })
end

return {
    {
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        opts = {},
        config = function(_, opts)
            local autopairs = require("nvim-autopairs")
            autopairs.setup(opts)
            local Rule = require("nvim-autopairs.rule")
            autopairs.add_rule(Rule(">", "</", tag_filetypes)
                :only_cr(between_tags))
        end,
    },
    {
        "windwp/nvim-ts-autotag",
        lazy = false,
        opts = { opts = { enable_rename = false } },
        config = function(_, opts)
            require("nvim-ts-autotag").setup(opts)
            vim.api.nvim_create_autocmd({ "FileType", "InsertEnter" }, {
                group = vim.api.nvim_create_augroup("AutotagCompletion", { clear = true }),
                callback = function(event) protect_tag_completion(event.buf) end,
            })
        end,
    },
}
