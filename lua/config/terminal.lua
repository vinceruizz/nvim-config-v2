local M = {}
local buffer, job, timer
local hidden_timeout_ms = 5 * 60 * 1000
local height_ratio = 0.30
local editor_windows = {}
local focus_returns = {}

local function is_editor(win)
    return win and vim.api.nvim_win_is_valid(win)
        and vim.api.nvim_win_get_config(win).relative == ""
        and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
end

local function resize_terminal()
    if not buffer or not vim.api.nvim_buf_is_valid(buffer) then return end
    for _, win in ipairs(vim.fn.win_findbuf(buffer)) do
        local editor = editor_windows[win]
        if editor and vim.api.nvim_win_is_valid(editor)
            and vim.api.nvim_win_get_tabpage(editor) == vim.api.nvim_win_get_tabpage(win) then
            local total = vim.api.nvim_win_get_height(editor) + vim.api.nvim_win_get_height(win)
            -- Leave the code pane larger, even on short screens.
            local height = math.max(1, math.min(math.floor(total * height_ratio), math.floor((total - 1) / 2)))
            if vim.api.nvim_win_get_height(win) ~= height then
                vim.api.nvim_win_set_height(win, height)
            end
        end
    end
end

vim.api.nvim_create_autocmd("VimResized", {
    group = vim.api.nvim_create_augroup("ProportionalTerminal", { clear = true }),
    callback = function() vim.schedule(resize_terminal) end,
})

vim.api.nvim_create_autocmd("WinClosed", {
    group = "ProportionalTerminal",
    callback = function(event)
        local win = tonumber(event.match)
        editor_windows[win], focus_returns[win] = nil, nil
    end,
})

local function cancel_timeout()
    if timer then
        timer:stop()
        timer:close()
        timer = nil
    end
end

local function visible(buf)
    return #vim.fn.win_findbuf(buf) > 0
end

local function terminate()
    cancel_timeout()
    local old_buffer, old_job = buffer, job
    buffer, job = nil, nil
    if old_job then
        vim.fn.jobstop(old_job)
    end
    if old_buffer and vim.api.nvim_buf_is_valid(old_buffer) then
        vim.api.nvim_buf_delete(old_buffer, { force = true })
    end
end

local function start_timeout(buf)
    if buffer ~= buf then return end
    cancel_timeout()
    if not vim.api.nvim_buf_is_valid(buf) or visible(buf) then
        return
    end
    timer = vim.defer_fn(function()
        timer = nil
        if buffer == buf and vim.api.nvim_buf_is_valid(buf) and not visible(buf) then
            terminate()
        end
    end, hidden_timeout_ms)
end

local function create_terminal()
    buffer = vim.api.nvim_get_current_buf()
    local buf = buffer
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    job = vim.fn.jobstart(vim.o.shell, { term = true })
    if job <= 0 then
        terminate()
        vim.notify("Unable to start terminal shell", vim.log.levels.ERROR)
        return false
    end

    vim.keymap.set("t", "<Esc>", [[<C-\><C-n>]], { buffer = buf, desc = "Leave terminal input mode" })
    -- Two separate mode mappings keep a single Escape immediate.
    vim.keymap.set("n", "<Esc>", M.toggle_focus, { buffer = buf, desc = "Return to editing pane" })
    vim.keymap.set("n", "q", M.toggle, { buffer = buf, desc = "Hide terminal split" })
    vim.keymap.set("t", "<C-g>", [[<C-\><C-n><Cmd>lua require("config.terminal").toggle()<CR>]], {
        buffer = buf,
        desc = "Hide terminal split",
    })
    vim.api.nvim_create_autocmd("BufHidden", {
        buffer = buf,
        callback = function()
            vim.schedule(function() start_timeout(buf) end)
        end,
    })
    vim.api.nvim_create_autocmd("BufWinEnter", {
        buffer = buf,
        callback = cancel_timeout,
    })
    vim.api.nvim_create_autocmd("BufWipeout", {
        buffer = buf,
        callback = function()
            if buffer == buf then
                cancel_timeout()
                if job then vim.fn.jobstop(job) end
                buffer, job = nil, nil
            end
        end,
    })
    return true
end

function M.toggle()
    cancel_timeout()
    if buffer and vim.api.nvim_buf_is_valid(buffer) and visible(buffer) then
        for _, win in ipairs(vim.fn.win_findbuf(buffer)) do
            -- Keep a usable editing window even if the terminal is the only pane.
            if #vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win)) == 1 then
                vim.api.nvim_win_set_buf(win, vim.api.nvim_create_buf(true, false))
            else
                vim.api.nvim_win_close(win, true)
            end
        end
        start_timeout(buffer)
        return
    end

    M.focus()
end

function M.toggle_focus()
    local win = vim.api.nvim_get_current_win()
    if buffer and vim.api.nvim_get_current_buf() == buffer then
        vim.cmd("stopinsert")
        local target = focus_returns[win]
        if not is_editor(target) then target = editor_windows[win] end
        if not is_editor(target) then
            for _, candidate in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
                if is_editor(candidate) then
                    target = candidate
                    break
                end
            end
        end
        if is_editor(target) then
            vim.api.nvim_set_current_win(target)
        else
            -- The previous editing pane may have been closed.
            vim.cmd("aboveleft new")
            target = vim.api.nvim_get_current_win()
        end
        focus_returns[win] = target
        return
    end

    M.focus()
    if is_editor(win) and vim.api.nvim_get_current_buf() == buffer then
        focus_returns[vim.api.nvim_get_current_win()] = win
    end
end

function M.focus()
    cancel_timeout()

    if buffer and (not vim.api.nvim_buf_is_valid(buffer) or not job or vim.fn.jobwait({ job }, 0)[1] ~= -1) then
        terminate()
    end

    if buffer then
        local windows = vim.fn.win_findbuf(buffer)
        local target = windows[1]
        for _, win in ipairs(windows) do
            if vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage() then
                target = win
                break
            end
        end
        if target then
            vim.api.nvim_set_current_win(target)
            vim.cmd("startinsert")
            return
        end
    end

    local editor = vim.api.nvim_get_current_win()
    vim.cmd("belowright new")
    local win = vim.api.nvim_get_current_win()
    editor_windows[win] = editor
    vim.wo[win].winfixheight = true
    if buffer then
        local empty = vim.api.nvim_get_current_buf()
        vim.api.nvim_win_set_buf(0, buffer)
        vim.api.nvim_buf_delete(empty, { force = true })
    elseif not create_terminal() then
        return
    end
    resize_terminal()
    vim.cmd("startinsert")
end

return M
