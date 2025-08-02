#!/bin/bash

# Java & Maven 环境管理工具
# 支持多版本安装、切换和管理

set -e

# 配置
JAVA_BASE_DIR="/usr/java"
MAVEN_BASE_DIR="/usr/maven"
TEMP_DIR="/tmp/java_maven_install"
ENV_CONFIG_FILE="/etc/profile.d/java_maven.sh"

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# 检查颜色支持
if [[ ! -t 1 ]] || [[ "${TERM:-}" == "dumb" ]] || ! command -v tput &> /dev/null; then
    RED='' GREEN='' YELLOW='' BLUE='' CYAN='' BOLD='' NC=''
fi

# 工具函数
log() {
    echo -e "${BLUE}[$(date '+%H:%M:%S')] $1${NC}"
}

success() {
    echo -e "${GREEN}✅ $1${NC}"
}

error() {
    echo -e "${RED}❌ $1${NC}"
    exit 1
}

warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

info() {
    echo -e "${CYAN}ℹ️  $1${NC}"
}

# 检查权限
check_permissions() {
    if [[ $EUID -ne 0 ]]; then
        error "需要root权限运行，请使用: sudo $0"
    fi
}

# 安装依赖工具
install_tools() {
    log "检查必要工具..."
    
    local tools_needed=()
    command -v wget &> /dev/null || tools_needed+=("wget")
    command -v tar &> /dev/null || tools_needed+=("tar")
    
    if [[ ${#tools_needed[@]} -gt 0 ]]; then
        log "安装必要工具: ${tools_needed[*]}"
        if command -v apt-get &> /dev/null; then
            apt-get update -qq && apt-get install -y "${tools_needed[@]}"
        elif command -v yum &> /dev/null; then
            yum install -y "${tools_needed[@]}"
        elif command -v dnf &> /dev/null; then
            dnf install -y "${tools_needed[@]}"
        else
            error "无法自动安装工具，请手动安装: ${tools_needed[*]}"
        fi
    fi
}

# 清理临时文件
cleanup() {
    [[ -d "$TEMP_DIR" ]] && rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

# ==================== Java 管理功能 ====================

# 获取可用的Java版本
get_available_java_versions() {
    echo "8 11 17 21"
}

# 检查已安装的Java版本
get_installed_java_versions() {
    local versions=()
    
    # 检查脚本管理的版本
    if [[ -d "$JAVA_BASE_DIR" ]]; then
        for dir in "$JAVA_BASE_DIR"/*; do
            if [[ -d "$dir" && -f "$dir/bin/java" ]]; then
                local version=$(basename "$dir")
                versions+=("$version")
            fi
        done
    fi
    
    echo "${versions[*]}"
}

# 检测系统中已有的Java安装
detect_existing_java() {
    local found_java=()
    
    # 首先检查当前可用的java命令
    if command -v java &> /dev/null; then
        local java_path=$(which java)
        # 跟踪java命令到实际安装目录
        local actual_java_path="$java_path"
        
        # 处理符号链接
        while [[ -L "$actual_java_path" ]]; do
            actual_java_path=$(readlink "$actual_java_path")
            # 如果是相对路径，需要转换为绝对路径
            if [[ "$actual_java_path" != /* ]]; then
                actual_java_path="$(dirname "$java_path")/$actual_java_path"
            fi
        done
        
        # 从java可执行文件路径推断JAVA_HOME
        local java_home_candidate=""
        if [[ "$actual_java_path" == */bin/java ]]; then
            java_home_candidate="${actual_java_path%/bin/java}"
        fi
        
        if [[ -n "$java_home_candidate" && -d "$java_home_candidate" ]]; then
            local java_version_output=$("$java_home_candidate/bin/java" -version 2>&1 | head -n 1)
            
            # 检查是否是Amazon Corretto并提取版本号
            if echo "$java_version_output" | grep -q "Corretto"; then
                local version_num=""
                if echo "$java_version_output" | grep -q "1\.8\."; then
                    version_num="8"
                elif echo "$java_version_output" | grep -q " 11\."; then
                    version_num="11"
                elif echo "$java_version_output" | grep -q " 17\."; then
                    version_num="17"
                elif echo "$java_version_output" | grep -q " 21\."; then
                    version_num="21"
                fi
                
                if [[ -n "$version_num" ]]; then
                    found_java+=("$version_num|$java_home_candidate|$(basename "$java_home_candidate")")
                fi
            fi
        fi
    fi
    
    # 检查常见的Java安装路径
    local common_paths=(
        "/usr/jdk"
        "/usr/lib/jvm"
        "/opt/java"
        "/opt/jdk"
        "/usr/java"
        "/Library/Java/JavaVirtualMachines"
    )
    
    for base_path in "${common_paths[@]}"; do
        if [[ -d "$base_path" ]]; then
            for java_dir in "$base_path"/*; do
                if [[ -d "$java_dir" && -f "$java_dir/bin/java" ]]; then
                    # 尝试获取Java版本信息
                    local java_version_output=$("$java_dir/bin/java" -version 2>&1 | head -n 1)
                    local dir_name=$(basename "$java_dir")
                    
                    # 检查是否是Amazon Corretto并提取版本号
                    if echo "$java_version_output" | grep -q "Corretto"; then
                        local version_num=""
                        if echo "$java_version_output" | grep -q "1\.8\."; then
                            version_num="8"
                        elif echo "$java_version_output" | grep -q " 11\."; then
                            version_num="11"
                        elif echo "$java_version_output" | grep -q " 17\."; then
                            version_num="17"
                        elif echo "$java_version_output" | grep -q " 21\."; then
                            version_num="21"
                        fi
                        
                        if [[ -n "$version_num" ]]; then
                            # 检查是否已经在列表中
                            local already_listed=false
                            for item in "${found_java[@]}"; do
                                if [[ "$item" == *"|$java_dir|"* ]]; then
                                    already_listed=true
                                    break
                                fi
                            done
                            
                            if ! $already_listed; then
                                found_java+=("$version_num|$java_dir|$dir_name")
                            fi
                        fi
                    fi
                fi
            done
        fi
    done
    
    # 检查当前JAVA_HOME环境变量
    if [[ -n "$JAVA_HOME" && -f "$JAVA_HOME/bin/java" ]]; then
        local java_version_output=$("$JAVA_HOME/bin/java" -version 2>&1 | head -n 1)
        if echo "$java_version_output" | grep -q "Corretto"; then
            local version_num=""
            if echo "$java_version_output" | grep -q "1\.8\."; then
                version_num="8"
            elif echo "$java_version_output" | grep -q " 11\."; then
                version_num="11"
            elif echo "$java_version_output" | grep -q " 17\."; then
                version_num="17"
            elif echo "$java_version_output" | grep -q " 21\."; then
                version_num="21"
            fi
            
            if [[ -n "$version_num" ]]; then
                # 检查是否已经在列表中
                local already_listed=false
                for item in "${found_java[@]}"; do
                    if [[ "$item" == *"|$JAVA_HOME|"* ]]; then
                        already_listed=true
                        break
                    fi
                done
                
                if ! $already_listed; then
                    found_java+=("$version_num|$JAVA_HOME|$(basename $JAVA_HOME)")
                fi
            fi
        fi
    fi
    
    echo "${found_java[*]}"
}

# 获取当前Java版本
get_current_java_version() {
    if [[ -n "${JAVA_HOME:-}" && -f "$JAVA_HOME/bin/java" ]]; then
        basename "$JAVA_HOME"
    else
        echo "none"
    fi
}

# 安装Java
install_java() {
    local version="$1"
    local install_dir="$JAVA_BASE_DIR/$version"
    
    if [[ -d "$install_dir" ]]; then
        warning "Java $version 已安装在 $install_dir"
        return 0
    fi
    
    log "开始安装 Amazon Corretto JDK $version..."
    
    # 下载URL根据版本确定
    local download_url
    case $version in
        8)  download_url="https://corretto.aws/downloads/latest/amazon-corretto-8-x64-linux-jdk.tar.gz" ;;
        11) download_url="https://corretto.aws/downloads/latest/amazon-corretto-11-x64-linux-jdk.tar.gz" ;;
        17) download_url="https://corretto.aws/downloads/latest/amazon-corretto-17-x64-linux-jdk.tar.gz" ;;
        21) download_url="https://corretto.aws/downloads/latest/amazon-corretto-21-x64-linux-jdk.tar.gz" ;;
        *) error "不支持的Java版本: $version" ;;
    esac
    
    # 创建临时目录
    mkdir -p "$TEMP_DIR"
    cd "$TEMP_DIR"
    
    # 下载
    log "下载 Java $version..."
    if ! wget --progress=bar:force:noscroll --timeout=60 --tries=3 "$download_url" -O "java-$version.tar.gz"; then
        error "下载失败，请检查网络连接"
    fi
    
    # 检查文件大小
    local file_size=$(stat -c%s "java-$version.tar.gz" 2>/dev/null || stat -f%z "java-$version.tar.gz" 2>/dev/null)
    if [[ $file_size -lt 52428800 ]]; then
        error "下载文件可能损坏，大小: $(($file_size/1024/1024))MB"
    fi
    
    success "下载完成，大小: $(($file_size/1024/1024))MB"
    
    # 解压安装
    log "解压并安装..."
    mkdir -p "$JAVA_BASE_DIR"
    
    if ! tar -xzf "java-$version.tar.gz"; then
        error "解压失败"
    fi
    
    # 查找解压目录
    local extracted_dir=$(find . -maxdepth 1 -name "*corretto*" -type d | head -n 1)
    if [[ -z "$extracted_dir" ]]; then
        error "找不到解压目录"
    fi
    
    # 移动到目标位置
    mv "$extracted_dir" "$install_dir"
    chown -R root:root "$install_dir"
    chmod -R 755 "$install_dir"
    
    success "Java $version 安装完成: $install_dir"
    
    # 验证安装
    if "$install_dir/bin/java" -version &>/dev/null; then
        success "Java $version 验证通过"
    else
        error "Java $version 验证失败"
    fi
}

# 列出Java版本
list_java_versions() {
    echo ""
    echo "==================== Java 版本管理 ===================="
    
    local available=($(get_available_java_versions))
    local installed=($(get_installed_java_versions))
    local current=$(get_current_java_version)
    local existing=($(detect_existing_java))
    
    echo -e "${BOLD}可安装版本:${NC}"
    for version in "${available[@]}"; do
        local status=""
        if [[ " ${installed[*]} " =~ " $version " ]]; then
            if [[ "$version" == "$current" ]]; then
                status="${GREEN}[已安装,当前使用]${NC}"
            else
                status="${YELLOW}[已安装]${NC}"
            fi
        else
            status="${RED}[未安装]${NC}"
        fi
        echo -e "  Java $version $status"
    done
    
    # 显示检测到的已有安装
    if [[ ${#existing[@]} -gt 0 ]]; then
        echo ""
        echo -e "${BOLD}检测到的已有安装:${NC}"
        for item in "${existing[@]}"; do
            IFS='|' read -r version path dirname <<< "$item"
            local is_managed=""
            if [[ " ${installed[*]} " =~ " $version " ]]; then
                is_managed=" ${GREEN}(已纳入管理)${NC}"
            else
                is_managed=" ${YELLOW}(未纳入管理)${NC}"
            fi
            echo -e "  Java $version - $dirname$is_managed"
            echo "    路径: $path"
        done
        
        echo ""
        echo -e "${CYAN}提示: 选择菜单选项 '11) 导入已有Java' 来纳入管理${NC}"
    fi
    
    if [[ ${#installed[@]} -gt 0 ]]; then
        echo ""
        echo -e "${BOLD}已管理的安装:${NC}"
        for version in "${installed[@]}"; do
            local marker=""
            [[ "$version" == "$current" ]] && marker=" ${GREEN}← 当前${NC}"
            echo -e "  $JAVA_BASE_DIR/$version$marker"
        done
    fi
    
    echo ""
    if [[ "$current" != "none" ]]; then
        echo -e "${BOLD}当前Java信息:${NC}"
        echo "  版本: $current"
        echo "  路径: $JAVA_HOME"
        if command -v java &> /dev/null; then
            echo "  详情: $(java -version 2>&1 | head -n 1)"
        fi
    else
        echo -e "${YELLOW}当前未配置Java环境${NC}"
    fi
}

# 切换Java版本
switch_java() {
    local version="$1"
    local java_home="$JAVA_BASE_DIR/$version"
    
    if [[ ! -d "$java_home" ]]; then
        error "Java $version 未安装，请先安装"
    fi
    
    if [[ ! -f "$java_home/bin/java" ]]; then
        error "Java $version 安装不完整"
    fi
    
    log "切换到 Java $version..."
    
    # 更新环境配置
    update_environment_config
    
    success "已切换到 Java $version"
    info "新终端中生效，或运行: source $ENV_CONFIG_FILE"
}

# 导入已有的Java安装
import_existing_java() {
    local existing=($(detect_existing_java))
    
    if [[ ${#existing[@]} -eq 0 ]]; then
        warning "未检测到可导入的Java安装"
        read -p "按回车键继续..."
        return
    fi
    
    echo ""
    echo "==================== 导入已有 Java ===================="
    echo "检测到以下Java安装:"
    
    local importable=()
    local installed=($(get_installed_java_versions))
    
    for i in "${!existing[@]}"; do
        IFS='|' read -r version path dirname <<< "${existing[i]}"
        if [[ ! " ${installed[*]} " =~ " $version " ]]; then
            importable+=("${existing[i]}")
            echo "  $((${#importable[@]}))) Java $version - $dirname"
            echo "      路径: $path"
        fi
    done
    
    if [[ ${#importable[@]} -eq 0 ]]; then
        warning "所有检测到的Java版本都已纳入管理"
        read -p "按回车键继续..."
        return
    fi
    
    echo "  0) 返回主菜单"
    echo ""
    
    read -p "请选择要导入的Java [0-${#importable[@]}]: " choice
    
    if [[ "$choice" == "0" ]]; then
        return
    elif [[ "$choice" =~ ^[1-9][0-9]*$ ]] && [[ $choice -le ${#importable[@]} ]]; then
        IFS='|' read -r version path dirname <<< "${importable[$((choice-1))]}"
        
        log "导入 Java $version 从 $path..."
        
        # 创建符号链接到我们的管理目录
        local target_dir="$JAVA_BASE_DIR/$version"
        mkdir -p "$JAVA_BASE_DIR"
        
        if [[ -e "$target_dir" ]]; then
            warning "目标目录已存在，创建备份..."
            mv "$target_dir" "${target_dir}.backup.$(date +%s)"
        fi
        
        ln -s "$path" "$target_dir"
        
        success "Java $version 已导入到管理系统"
        info "原路径: $path"
        info "管理路径: $target_dir (符号链接)"
        
        # 更新环境配置
        update_environment_config
        
        read -p "按回车键继续..."
    else
        error "无效选择"
    fi
}
    local version="$1"
    local java_home="$JAVA_BASE_DIR/$version"
    
    if [[ ! -d "$java_home" ]]; then
        warning "Java $version 未安装"
        return 0
    fi
    
    local current=$(get_current_java_version)
    if [[ "$version" == "$current" ]]; then
        warning "正在卸载当前使用的Java版本"
    fi
    
    log "卸载 Java $version..."
    rm -rf "$java_home"
    
    # 如果是当前版本，需要重新配置环境
    if [[ "$version" == "$current" ]]; then
        update_environment_config
    fi
    
    success "Java $version 已卸载"
}

# ==================== Maven 管理功能 ====================

# 获取Maven最新版本
get_latest_maven_version() {
    if command -v curl &> /dev/null; then
        curl -s "https://api.github.com/repos/apache/maven/releases/latest" 2>/dev/null | \
            grep -o '"tag_name": *"[^"]*"' | \
            sed 's/"tag_name": *"maven-\([^"]*\)"/\1/' 2>/dev/null || echo "3.9.9"
    else
        echo "3.9.9"
    fi
}

# 检查已安装的Maven版本
get_installed_maven_versions() {
    local versions=()
    if [[ -d "$MAVEN_BASE_DIR" ]]; then
        for dir in "$MAVEN_BASE_DIR"/*; do
            if [[ -d "$dir" && -f "$dir/bin/mvn" ]]; then
                local version=$(basename "$dir")
                versions+=("$version")
            fi
        done
    fi
    echo "${versions[*]}"
}

# 获取当前Maven版本
get_current_maven_version() {
    if [[ -n "${MAVEN_HOME:-}" && -f "$MAVEN_HOME/bin/mvn" ]]; then
        basename "$MAVEN_HOME"
    else
        echo "none"
    fi
}

# 安装Maven
install_maven() {
    local version="$1"
    local install_dir="$MAVEN_BASE_DIR/$version"
    
    if [[ -z "$version" ]]; then
        version=$(get_latest_maven_version)
        log "获取最新版本: $version"
    fi
    
    if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        error "无效的版本号: $version"
    fi
    
    if [[ -d "$install_dir" ]]; then
        warning "Maven $version 已安装在 $install_dir"
        return 0
    fi
    
    log "开始安装 Maven $version..."
    
    # 创建临时目录
    mkdir -p "$TEMP_DIR"
    cd "$TEMP_DIR"
    
    # 下载
    local download_url="https://archive.apache.org/dist/maven/maven-3/${version}/binaries/apache-maven-${version}-bin.tar.gz"
    log "下载 Maven $version..."
    
    local download_success=false
    
    # 尝试主要下载源
    if wget --progress=bar:force:noscroll --timeout=60 --tries=2 "$download_url" -O "maven-$version.tar.gz" 2>/dev/null; then
        download_success=true
    else
        # 尝试镜像源
        local mirror_url="https://mirrors.tuna.tsinghua.edu.cn/apache/maven/maven-3/${version}/binaries/apache-maven-${version}-bin.tar.gz"
        log "尝试镜像源..."
        if wget --progress=bar:force:noscroll --timeout=60 --tries=2 "$mirror_url" -O "maven-$version.tar.gz" 2>/dev/null; then
            download_success=true
        fi
    fi
    
    if ! $download_success; then
        error "下载失败，请检查网络连接或版本号"
    fi
    
    # 检查文件大小
    local file_size=$(stat -c%s "maven-$version.tar.gz" 2>/dev/null || stat -f%z "maven-$version.tar.gz" 2>/dev/null)
    if [[ $file_size -lt 5242880 ]]; then
        error "下载文件可能损坏，大小: $(($file_size/1024/1024))MB"
    fi
    
    success "下载完成，大小: $(($file_size/1024/1024))MB"
    
    # 解压安装
    log "解压并安装..."
    if ! tar -xzf "maven-$version.tar.gz"; then
        error "解压失败"
    fi
    
    # 查找解压目录
    local extracted_dir=$(find . -maxdepth 1 -name "*maven*" -type d | head -n 1)
    if [[ -z "$extracted_dir" ]]; then
        error "找不到解压目录"
    fi
    
    # 移动到目标位置
    mkdir -p "$MAVEN_BASE_DIR"
    mv "$extracted_dir" "$install_dir"
    chown -R root:root "$install_dir"
    chmod -R 755 "$install_dir"
    
    success "Maven $version 安装完成: $install_dir"
    
    # 验证安装
    if "$install_dir/bin/mvn" -version &>/dev/null; then
        success "Maven $version 验证通过"
    else
        error "Maven $version 验证失败"
    fi
}

# 列出Maven版本
list_maven_versions() {
    echo ""
    echo "==================== Maven 版本管理 ===================="
    
    local installed=($(get_installed_maven_versions))
    local current=$(get_current_maven_version)
    local latest=$(get_latest_maven_version)
    
    echo -e "${BOLD}最新版本:${NC} $latest"
    
    if [[ ${#installed[@]} -gt 0 ]]; then
        echo ""
        echo -e "${BOLD}已安装版本:${NC}"
        for version in "${installed[@]}"; do
            local marker=""
            [[ "$version" == "$current" ]] && marker=" ${GREEN}← 当前${NC}"
            echo -e "  $version$marker"
            echo "    路径: $MAVEN_BASE_DIR/$version"
        done
    else
        echo ""
        echo -e "${YELLOW}暂无已安装版本${NC}"
    fi
    
    echo ""
    if [[ "$current" != "none" ]]; then
        echo -e "${BOLD}当前Maven信息:${NC}"
        echo "  版本: $current"
        echo "  路径: $MAVEN_HOME"
        if command -v mvn &> /dev/null; then
            echo "  详情: $(mvn -version 2>&1 | head -n 1)"
        fi
    else
        echo -e "${YELLOW}当前未配置Maven环境${NC}"
    fi
}

# 切换Maven版本
switch_maven() {
    local version="$1"
    local maven_home="$MAVEN_BASE_DIR/$version"
    
    if [[ ! -d "$maven_home" ]]; then
        error "Maven $version 未安装，请先安装"
    fi
    
    if [[ ! -f "$maven_home/bin/mvn" ]]; then
        error "Maven $version 安装不完整"
    fi
    
    log "切换到 Maven $version..."
    
    # 更新环境配置
    update_environment_config
    
    success "已切换到 Maven $version"
    info "新终端中生效，或运行: source $ENV_CONFIG_FILE"
}

# 卸载Maven版本
uninstall_maven() {
    local version="$1"
    local maven_home="$MAVEN_BASE_DIR/$version"
    
    if [[ ! -d "$maven_home" ]]; then
        warning "Maven $version 未安装"
        return 0
    fi
    
    local current=$(get_current_maven_version)
    if [[ "$version" == "$current" ]]; then
        warning "正在卸载当前使用的Maven版本"
    fi
    
    log "卸载 Maven $version..."
    rm -rf "$maven_home"
    
    # 如果是当前版本，需要重新配置环境
    if [[ "$version" == "$current" ]]; then
        update_environment_config
    fi
    
    success "Maven $version 已卸载"
}

# ==================== 环境配置管理 ====================

# 更新环境配置
update_environment_config() {
    log "更新环境配置..."
    
    # 获取当前的Java和Maven设置
    local java_versions=($(get_installed_java_versions))
    local maven_versions=($(get_installed_maven_versions))
    
    # 选择默认版本（最新安装的）
    local default_java=""
    local default_maven=""
    
    if [[ ${#java_versions[@]} -gt 0 ]]; then
        # 选择版本号最高的作为默认
        default_java=$(printf '%s\n' "${java_versions[@]}" | sort -V | tail -n 1)
    fi
    
    if [[ ${#maven_versions[@]} -gt 0 ]]; then
        # 选择版本号最高的作为默认
        default_maven=$(printf '%s\n' "${maven_versions[@]}" | sort -V | tail -n 1)
    fi
    
    # 生成配置文件
    cat > "$ENV_CONFIG_FILE" << EOF
#!/bin/bash
# Java & Maven Environment Configuration
# Generated by Java & Maven Manager on $(date)

EOF
    
    if [[ -n "$default_java" ]]; then
        cat >> "$ENV_CONFIG_FILE" << EOF
# Java Configuration
export JAVA_HOME="$JAVA_BASE_DIR/$default_java"
export JRE_HOME="\$JAVA_HOME"
export PATH="\$JAVA_HOME/bin:\$PATH"

EOF
    fi
    
    if [[ -n "$default_maven" ]]; then
        cat >> "$ENV_CONFIG_FILE" << EOF
# Maven Configuration
export MAVEN_HOME="$MAVEN_BASE_DIR/$default_maven"
export M2_HOME="\$MAVEN_HOME"
export PATH="\$MAVEN_HOME/bin:\$PATH"

EOF
    fi
    
    chmod +x "$ENV_CONFIG_FILE"
    
    success "环境配置已更新: $ENV_CONFIG_FILE"
}

# ==================== 菜单系统 ====================

# 显示主菜单
show_main_menu() {
    clear
    echo ""
    echo "========================================="
    echo -e "${BOLD}${CYAN}    Java & Maven 环境管理工具${NC}"
    echo "========================================="
    echo ""
    echo "请选择操作："
    echo ""
    echo "  ${BOLD}Java 管理${NC}"
    echo "    1) 安装 Java 版本"
    echo "    2) 列出 Java 版本"
    echo "    3) 切换 Java 版本"
    echo "    4) 卸载 Java 版本"
    echo ""
    echo "  ${BOLD}Maven 管理${NC}"
    echo "    5) 安装 Maven 版本"
    echo "    6) 列出 Maven 版本"
    echo "    7) 切换 Maven 版本"
    echo "    8) 卸载 Maven 版本"
    echo ""
    echo "  ${BOLD}系统管理${NC}"
    echo "    9) 显示当前环境"
    echo "   10) 重新加载环境"
    echo "   11) 导入已有Java"
    echo "    0) 退出"
    echo ""
    echo "========================================="
}

# Java安装菜单
java_install_menu() {
    echo ""
    echo "==================== 安装 Java ===================="
    echo "可安装版本:"
    local versions=($(get_available_java_versions))
    for i in "${!versions[@]}"; do
        echo "  $((i+1))) Java ${versions[i]}"
    done
    echo "  0) 返回主菜单"
    echo ""
    
    read -p "请选择版本 [0-${#versions[@]}]: " choice
    
    if [[ "$choice" == "0" ]]; then
        return
    elif [[ "$choice" =~ ^[1-9][0-9]*$ ]] && [[ $choice -le ${#versions[@]} ]]; then
        local version="${versions[$((choice-1))]}"
        install_java "$version"
        read -p "按回车键继续..."
    else
        error "无效选择"
    fi
}

# Java切换菜单
java_switch_menu() {
    local installed=($(get_installed_java_versions))
    
    if [[ ${#installed[@]} -eq 0 ]]; then
        warning "没有已安装的Java版本"
        read -p "按回车键继续..."
        return
    fi
    
    echo ""
    echo "==================== 切换 Java ===================="
    echo "已安装版本:"
    for i in "${!installed[@]}"; do
        echo "  $((i+1))) Java ${installed[i]}"
    done
    echo "  0) 返回主菜单"
    echo ""
    
    read -p "请选择版本 [0-${#installed[@]}]: " choice
    
    if [[ "$choice" == "0" ]]; then
        return
    elif [[ "$choice" =~ ^[1-9][0-9]*$ ]] && [[ $choice -le ${#installed[@]} ]]; then
        local version="${installed[$((choice-1))]}"
        switch_java "$version"
        read -p "按回车键继续..."
    else
        error "无效选择"
    fi
}

# Java卸载菜单
java_uninstall_menu() {
    local installed=($(get_installed_java_versions))
    
    if [[ ${#installed[@]} -eq 0 ]]; then
        warning "没有已安装的Java版本"
        read -p "按回车键继续..."
        return
    fi
    
    echo ""
    echo "==================== 卸载 Java ===================="
    echo "已安装版本:"
    for i in "${!installed[@]}"; do
        echo "  $((i+1))) Java ${installed[i]}"
    done
    echo "  0) 返回主菜单"
    echo ""
    
    read -p "请选择要卸载的版本 [0-${#installed[@]}]: " choice
    
    if [[ "$choice" == "0" ]]; then
        return
    elif [[ "$choice" =~ ^[1-9][0-9]*$ ]] && [[ $choice -le ${#installed[@]} ]]; then
        local version="${installed[$((choice-1))]}"
        echo ""
        warning "即将卸载 Java $version"
        read -p "确认卸载? [y/N]: " confirm
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            uninstall_java "$version"
        else
            info "已取消"
        fi
        read -p "按回车键继续..."
    else
        error "无效选择"
    fi
}

# Maven安装菜单
maven_install_menu() {
    echo ""
    echo "==================== 安装 Maven ===================="
    echo "  1) 安装最新版本"
    echo "  2) 安装指定版本"
    echo "  0) 返回主菜单"
    echo ""
    
    read -p "请选择 [0-2]: " choice
    
    case "$choice" in
        0) return ;;
        1) 
            local latest=$(get_latest_maven_version)
            echo ""
            info "将安装最新版本: $latest"
            install_maven "$latest"
            read -p "按回车键继续..."
            ;;
        2)
            echo ""
            read -p "请输入版本号 (如: 3.9.9): " version
            if [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
                install_maven "$version"
            else
                error "无效的版本号格式"
            fi
            read -p "按回车键继续..."
            ;;
        *) error "无效选择" ;;
    esac
}

# Maven切换菜单
maven_switch_menu() {
    local installed=($(get_installed_maven_versions))
    
    if [[ ${#installed[@]} -eq 0 ]]; then
        warning "没有已安装的Maven版本"
        read -p "按回车键继续..."
        return
    fi
    
    echo ""
    echo "==================== 切换 Maven ===================="
    echo "已安装版本:"
    for i in "${!installed[@]}"; do
        echo "  $((i+1))) Maven ${installed[i]}"
    done
    echo "  0) 返回主菜单"
    echo ""
    
    read -p "请选择版本 [0-${#installed[@]}]: " choice
    
    if [[ "$choice" == "0" ]]; then
        return
    elif [[ "$choice" =~ ^[1-9][0-9]*$ ]] && [[ $choice -le ${#installed[@]} ]]; then
        local version="${installed[$((choice-1))]}"
        switch_maven "$version"
        read -p "按回车键继续..."
    else
        error "无效选择"
    fi
}

# Maven卸载菜单
maven_uninstall_menu() {
    local installed=($(get_installed_maven_versions))
    
    if [[ ${#installed[@]} -eq 0 ]]; then
        warning "没有已安装的Maven版本"
        read -p "按回车键继续..."
        return
    fi
    
    echo ""
    echo "==================== 卸载 Maven ===================="
    echo "已安装版本:"
    for i in "${!installed[@]}"; do
        echo "  $((i+1))) Maven ${installed[i]}"
    done
    echo "  0) 返回主菜单"
    echo ""
    
    read -p "请选择要卸载的版本 [0-${#installed[@]}]: " choice
    
    if [[ "$choice" == "0" ]]; then
        return
    elif [[ "$choice" =~ ^[1-9][0-9]*$ ]] && [[ $choice -le ${#installed[@]} ]]; then
        local version="${installed[$((choice-1))]}"
        echo ""
        warning "即将卸载 Maven $version"
        read -p "确认卸载? [y/N]: " confirm
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            uninstall_maven "$version"
        else
            info "已取消"
        fi
        read -p "按回车键继续..."
    else
        error "无效选择"
    fi
}

# 显示当前环境
show_current_environment() {
    echo ""
    echo "==================== 当前环境 ===================="
    
    echo -e "${BOLD}Java 环境:${NC}"
    if [[ -n "${JAVA_HOME:-}" ]]; then
        echo "  JAVA_HOME: $JAVA_HOME"
        if command -v java &> /dev/null; then
            echo "  版本信息: $(java -version 2>&1 | head -n 1)"
        fi
    else
        echo "  未配置"
    fi
    
    echo ""
    echo -e "${BOLD}Maven 环境:${NC}"
    if [[ -n "${MAVEN_HOME:-}" ]]; then
        echo "  MAVEN_HOME: $MAVEN_HOME"
        if command -v mvn &> /dev/null; then
            echo "  版本信息: $(mvn -version 2>&1 | head -n 1)"
        fi
    else
        echo "  未配置"
    fi
    
    echo ""
    echo -e "${BOLD}配置文件:${NC} $ENV_CONFIG_FILE"
    
    if [[ -f "$ENV_CONFIG_FILE" ]]; then
        echo -e "${BOLD}要在当前终端生效，请运行:${NC}"
        echo "  source $ENV_CONFIG_FILE"
    fi
    
    read -p "按回车键继续..."
}

# 重新加载环境
reload_environment() {
    log "重新加载环境配置..."
    
    if [[ -f "$ENV_CONFIG_FILE" ]]; then
        source "$ENV_CONFIG_FILE"
        success "环境已重新加载"
        
        # 显示当前环境
        show_current_environment
    else
        warning "配置文件不存在，正在重新生成..."
        update_environment_config
        read -p "按回车键继续..."
    fi
}

# 主循环
main() {
    check_permissions
    install_tools
    
    # 确保基础目录存在
    mkdir -p "$JAVA_BASE_DIR" "$MAVEN_BASE_DIR"
    
    while true; do
        show_main_menu
        read -p "请选择操作 [0-11]: " choice
        
        case "$choice" in
            1) java_install_menu ;;
            2) list_java_versions; read -p "按回车键继续..." ;;
            3) java_switch_menu ;;
            4) java_uninstall_menu ;;
            5) maven_install_menu ;;
            6) list_maven_versions; read -p "按回车键继续..." ;;
            7) maven_switch_menu ;;
            8) maven_uninstall_menu ;;
            9) show_current_environment ;;
            10) reload_environment ;;
            11) import_existing_java ;;
            0) 
                echo ""
                success "感谢使用 Java & Maven 环境管理工具！"
                exit 0
                ;;
            *) 
                echo ""
                error "无效选择，请输入 0-11"
                sleep 1
                ;;
        esac
    done
}

# 启动程序
main "$@"