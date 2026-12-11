local M = {}

local trigger = ">>"
local braces = {
    ["if"] = "if (${1:condition}) {\n\t$0\n}",
    ["for"] = "for (int ${1:i} = 0; $1 < ${2:count}; ++$1) {\n\t$0\n}",
}
local templates = {
    c = vim.tbl_extend("force", braces, { main = "int main(void) {\n\t$0\n\treturn 0;\n}" }),
    cpp = vim.tbl_extend("force", braces, { main = "int main() {\n\t$0\n\treturn 0;\n}" }),
    cs = vim.tbl_extend("force", braces, { main = "static void Main(string[] args) {\n\t$0\n}" }),
    java = vim.tbl_extend("force", braces, { main = "public static void main(String[] args) {\n\t$0\n}" }),
    python = {
        main = 'if __name__ == "__main__":\n\t$0',
        ["if"] = "if ${1:condition}:\n\t$0",
        ["for"] = "for ${1:item} in ${2:items}:\n\t$0",
        fn = "def ${1:name}(${2:args}):\n\t$0",
    },
    lua = {
        ["if"] = "if ${1:condition} then\n\t$0\nend",
        ["for"] = "for ${1:i} = 1, ${2:count} do\n\t$0\nend",
        fn = "local function ${1:name}(${2:args})\n\t$0\nend",
    },
    javascript = {
        ["if"] = braces["if"],
        ["for"] = "for (const ${1:item} of ${2:items}) {\n\t$0\n}",
        fn = "function ${1:name}(${2:args}) {\n\t$0\n}",
    },
}
templates.typescript = templates.javascript
local react_component = "export default function ${TM_FILENAME_BASE}() {\n\treturn (\n\t\t<div>\n\t\t\t$0\n\t\t</div>\n\t);\n}"
local react_memo_component = "import { memo } from \"react\";\n\nfunction ${TM_FILENAME_BASE}() {\n\treturn (\n\t\t<div>\n\t\t\t$0\n\t\t</div>\n\t);\n}\n\nexport default memo(${TM_FILENAME_BASE});"
local react = vim.tbl_extend("force", templates.javascript, {
    rfce = react_component,
    rfmc = react_memo_component
})
templates.javascriptreact = react
templates.typescriptreact = react

function M.query(bufnr, before_cursor)
    if not templates[vim.bo[bufnr].filetype] then return nil end
    return before_cursor:match("%f[>]" .. trigger .. "([%w_]*)$")
end

local function request_query(bufnr, position, encoding)
    local line = vim.api.nvim_buf_get_lines(bufnr, position.line, position.line + 1, false)[1] or ""
    local byte = vim.str_byteindex(line, encoding, position.character, false)
    return M.query(bufnr, line:sub(1, byte))
end

function M.has_trigger(bufnr, position, encoding)
    return request_query(bufnr, position, encoding) ~= nil
end

function M.items(params)
    local current = vim.api.nvim_get_current_buf()
    local bufnr = vim.uri_from_bufnr(current) == params.textDocument.uri and current
        or vim.uri_to_bufnr(params.textDocument.uri)
    local position = params.position
    local query = request_query(bufnr, position, "utf-16")
    local items = {}
    if not query then return items end
    local filetype = vim.bo[bufnr].filetype
    local range = {
        start = { line = position.line, character = position.character - #trigger - #query },
        ["end"] = position,
    }
    for label, body in pairs(templates[filetype]) do
        if vim.startswith(label, query) then
            items[#items + 1] = {
                label = label, filterText = trigger .. label,
                textEdit = { range = range, newText = body },
                kind = vim.lsp.protocol.CompletionItemKind.Snippet,
                insertTextFormat = vim.lsp.protocol.InsertTextFormat.Snippet,
                documentation = { kind = "markdown", value = "```" .. filetype .. "\n" .. body .. "\n```" },
            }
        end
    end
    table.sort(items, function(a, b) return a.label < b.label end)
    return items
end

function M.attach(bufnr)
    if not templates[vim.bo[bufnr].filetype] then return end
    -- A local completion-only source lets native completion own expansion,
    -- placeholder navigation, cancellation, and buffer lifecycle.
    vim.lsp.start({
        name = "prefixed-snippets",
        cmd = function(dispatchers)
            local closing, request_id = false, 0
            local function close()
                if closing then return end
                closing = true
                dispatchers.on_exit(0, 0)
            end
            return {
                request = function(method, params, callback)
                    request_id = request_id + 1
                    local id, result = request_id, nil
                    if method == "initialize" then
                        result = { capabilities = { completionProvider = {}, positionEncoding = "utf-16" } }
                    elseif method == "textDocument/completion" then
                        result = { isIncomplete = true, items = M.items(params) }
                    end
                    vim.schedule(function() callback(nil, result, id) end)
                    return true, id
                end,
                notify = function(method)
                    if method == "exit" then close() end
                    return true
                end,
                is_closing = function() return closing end,
                terminate = close,
            }
        end,
    }, { bufnr = bufnr })
end

return M
