-- Makes Media/Minimal.tga: 64x32, white, a little darker towards the top and bottom edges.
local W, H = 64, 32
local out = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, W, 0, H, 0, 32, 0x28) }
for y = 0, H - 1 do
	local edge = math.abs((y + 0.5) / H - 0.45) / 0.55
	local v = math.floor(255 * (1 - 0.18 * edge ^ 2) + 0.5)
	out[#out + 1] = string.char(v, v, v, 255):rep(W)
end
local file = assert(io.open("Media/Minimal.tga", "wb"))
file:write(table.concat(out))
file:close()
