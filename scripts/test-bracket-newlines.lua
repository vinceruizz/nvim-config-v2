-- Run from the config directory with installed plugins and parsers:
-- nvim --headless -u NONE -i NONE -n '+luafile scripts/test-bracket-newlines.lua'
vim.opt.rtp:prepend(vim.fn.getcwd())
for _, plugin in ipairs({ 'nvim-autopairs', 'nvim-ts-autotag', 'nvim-treesitter' }) do
    vim.opt.rtp:append(vim.fn.stdpath('data') .. '/lazy/' .. plugin)
end
vim.cmd('runtime plugin/filetypes.lua')
vim.cmd('filetype indent on')
for _, spec in ipairs(require('plugins.autopairs')) do spec.config(spec, spec.opts) end
require('config.treesitter')
vim.bo.autoindent=true
vim.bo.smartindent=true
vim.bo.expandtab=true
vim.bo.shiftwidth=4
local later=function(fn) vim.defer_fn(function() local ok,err=pcall(fn); if not ok then print(err); vim.cmd('cquit 1') end end,150) end
vim.api.nvim_create_autocmd('LspAttach',{callback=function(ev)
    require('config.completion').attach(vim.lsp.get_client_by_id(ev.data.client_id),ev.buf)
    local cases = {
        { key = '{', lines = { '{', '    ', '}' }, cursor = { 2, 4 } },
        { key = '(', lines = { '(', '', ')' }, cursor = { 2, 0 } },
        { key = '{', menu = true, lines = { '{', '    ', '}' }, cursor = { 2, 4 } },
        { key = '<lt>div', filetype = 'typescriptreact', lines = { '<div>', '  ', '</div>' }, cursor = { 2, 2 } },
    }
    local function run(index)
        local case = cases[index]
        if not case then
            print('PASS: bracket and tag newlines preserve pairs and cursor placement with completion open')
            vim.cmd('qa!')
            return
        end
        vim.api.nvim_buf_set_lines(0, 0, -1, false, { '' })
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        if case.filetype then
            vim.bo.filetype = case.filetype
            vim.bo.shiftwidth = 2
        end
        vim.api.nvim_input('i' .. case.key)
        later(function()
            if case.menu then vim.fn.complete(2, { 'example' }) end
            if case.filetype then
                -- Reproduce a tag-name suggestion that's still open when the tag is finished.
                vim.fn.complete(2, { 'div', 'div2' })
                assert(vim.fn.pumvisible() == 1)
            end
            vim.api.nvim_input(case.filetype and '><CR>' or '<CR>')
            later(function()
                local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
                assert(vim.deep_equal(lines, case.lines), vim.inspect(lines))
                assert(vim.deep_equal(vim.api.nvim_win_get_cursor(0), case.cursor),
                    vim.inspect(vim.api.nvim_win_get_cursor(0)))
                vim.api.nvim_input('<Esc>')
                later(function() run(index + 1) end)
            end)
        end)
    end
    run(1)
end})
vim.lsp.start({name='test',cmd=function()
    local closing=false
    return {request=function(method,params,cb)
        vim.schedule(function() cb(nil,method=='initialize' and {capabilities={completionProvider={}}} or {}) end)
        return true,1
    end,notify=function() return true end,is_closing=function() return closing end,terminate=function() closing=true end}
end})
vim.defer_fn(function() vim.cmd('cquit 1') end,4000)
