#pragma once
#include <algorithm>
#include <array>
#include <cassert>
#include <climits>
#include <cmath>
#include <codecvt>
#include <cstdint>
#include <cstring>
#include <deque>
#include <exception>
#include <functional>
#include <list>
#include <locale>
#include <map>
#include <memory>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace sxstd {
template<class T> using ref_unsync_ptr = std::shared_ptr<T>;
struct StringUtility {
    using UTF8=std::conditional_t<sizeof(wchar_t)==2,std::codecvt_utf8_utf16<wchar_t>,std::codecvt_utf8<wchar_t>>;
    static std::wstring ConvertMultiToWide(const std::string& s){return std::wstring_convert<UTF8>().from_bytes(s);}
    static std::string ConvertWideToMulti(const std::wstring& s){return std::wstring_convert<UTF8>().to_bytes(s);}
    static std::string Format(const char* message){return message;}
    template<typename... A>static std::string Format(const char* fmt,A... args){
        char buffer[2048]={};std::snprintf(buffer,sizeof buffer,fmt,args...);return buffer;
    }
    template<typename... A>static std::wstring Format(const wchar_t* fmt,A... args){
        wchar_t buffer[2048]={};std::swprintf(buffer,2048,fmt,args...);return buffer;
    }
    static std::wstring Trim(const std::wstring& s){
        auto a=s.find_first_not_of(L" \t\n\r");
        return a==s.npos?L"":s.substr(a,s.find_last_not_of(L" \t\n\r")-a+1);
    }
    static std::wstring ParseStringWithEscape(const std::wstring& s){
        std::wstring out;
        for(size_t i=0;i<s.size();i++){
            if(s[i]!=L'\\'||i+1==s.size()){out+=s[i];continue;}
            auto c=s[++i];out+=c=='n'?L'\n':c=='r'?L'\r':c=='t'?L'\t':c;
        }
        return out;
    }
};
inline std::string to_mbcs(const std::wstring& s){return StringUtility::ConvertWideToMulti(s);}
inline std::wstring to_wide(const std::string& s){return StringUtility::ConvertMultiToWide(s);}
}

namespace sxstd {
class wexception {
    std::wstring message;
public:
    wexception(const std::string& s):message(to_wide(s)){}
    wexception(std::wstring s):message(std::move(s)){}
    const std::wstring& GetMessageW() const {return message;}
    const wchar_t* what() const {return message.c_str();}
};
}
