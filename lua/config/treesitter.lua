vim.api.nvim_create_autocmd("FileType", {
    pattern = {
        "lua",
        "python",
        "c",
        "cpp",
        "javascript",
        "javascriptreact",
        "typescript",
        "typescriptreact",
        "css",
        "html",
        "java",
        "cs",
    },
    callback = function(args)
        if pcall(vim.treesitter.start, args.buf)
            and (args.match == "javascript" or args.match == "javascriptreact" or args.match == "typescriptreact") then
            vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end
    end,
})
