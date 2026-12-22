local data = vim.fn.readblob("~/Pictures/Wallpapers/Qz5wagr.jpeg")

vim.ui.set(data, {
    col = 10,
    row = 10
})
