"""为锁定的Sub封包读取器建立中央目录索引，不缓存解密后的资源内容。"""


def patch(header, source):
    header = header.replace('#include <mutex>', '#include <mutex>\n#include <unordered_map>\n#include <cstdint>')
    anchor = '\t\tvoid* m_archive{};'
    assert header.count(anchor) == 1, 'Sub封包类布局变化'
    header = header.replace(anchor, anchor + '''
        bool locateIndexed(std::string_view name);
        std::unordered_map<std::string, int64_t> m_entry_positions;
''')
    lookup = 'MZ_OK != mz_zip_reader_locate_entry(m_archive, name_z.c_str(), false)'
    assert source.count(lookup) == 6, 'Sub封包查找入口变化'
    source = source.replace(lookup, '!locateIndexed(name_z)')
    opened = '\t\treturn true;\n\t}\n}\nnamespace core {\n\tbool IFileSystemArchive::createFromFile'
    assert source.count(opened) == 1, 'Sub封包打开入口变化'
    source = source.replace(opened, '''
        // 原实现每次从头扫描中央目录；几千张图片会重复遍历数千万条成员。
        // 仅在挂载时记录位置，仍由minizip负责解密、解压与CRC校验。
        void* zip{};
        if (MZ_OK != mz_zip_reader_get_zip_handle(m_archive, &zip)) return false;
        int32_t status = mz_zip_reader_goto_first_entry(m_archive);
        while (status == MZ_OK) {
            mz_zip_file* info{};
            if (MZ_OK != mz_zip_reader_entry_get_info(m_archive, &info)) return false;
            std::string key(info->filename, info->filename_size);
            for (char& c : key) if (c == '\\\\') c = '/';
            m_entry_positions.try_emplace(std::move(key), mz_zip_get_entry(zip));
            status = mz_zip_reader_goto_next_entry(m_archive);
        }
        return status == MZ_END_OF_LIST;
    }

    bool FileSystemArchive::locateIndexed(std::string_view name) {
        // 与mz_zip_path_compare(..., false)一致：仅统一斜线，保留大小写和目录末尾斜线。
        std::string key(name);
        for (char& c : key) if (c == '\\\\') c = '/';
        auto const entry = m_entry_positions.find(key);
        if (entry == m_entry_positions.end()) return false;
        void* zip{};
        if (MZ_OK != mz_zip_reader_get_zip_handle(m_archive, &zip)) return false;
        if (MZ_OK == mz_zip_entry_is_open(zip)) mz_zip_reader_entry_close(m_archive);
        if (MZ_OK != mz_zip_goto_entry(zip, entry->second)) return false;
        // 同步reader的file_info；已位于匹配成员，此调用不会进入线性扫描。
        return MZ_OK == mz_zip_reader_locate_entry(m_archive, key.c_str(), false);
    }
}
namespace core {
    bool IFileSystemArchive::createFromFile''')
    return header, source
