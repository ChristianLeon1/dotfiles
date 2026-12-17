-- Carga la configuración por defecto de NvChad
-- (capabilities, on_init y mapeos LSP vía LspAttach ya se aplican globalmente)
require("nvchad.configs.lspconfig").defaults()

-- Lista de servidores (incluyendo texlab para LaTeX)
local servers = { "html", "cssls", "texlab", "pyright" }
vim.lsp.enable(servers)

-- read :h vim.lsp.config for changing options of lsp servers
