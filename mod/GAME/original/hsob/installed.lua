-- 只在完整导入的本机资源可见时开放真珠岛。
return FileExist and FileExist('Resources/HSOB/catalog.lua') and FileExist('Resources/HSOB/script.bin') or false
