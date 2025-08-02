#!/bin/bash

# Amazon Corretto JDK 21 安装脚本
# 作者: Auto Generated
# 日期: $(date)

set -e  # 遇到错误立即退出

# 配置变量
JDK_VERSION="21"
JDK_URL="https://corretto.aws/downloads/latest/amazon-corretto-21-x64-linux-jdk.tar.gz"
INSTALL_DIR="/usr/jdk"
JDK_HOME="${INSTALL_DIR}/amazon-corretto-${JDK_VERSION}"
TEMP_DIR="/tmp/jdk_install"
LOG_FILE=""  # 将在check_permissions函数中设置
BACKUP_DIR="/tmp/java_backup_$(date +%Y%m%d_%H%M%S)"

# 环境变量配置方式选择
# 1 = 创建独立的/etc/profile.d/java.sh文件（推荐，易于管理）
# 2 = 直接修改/etc/profile文件（传统方式）
CONFIG_METHOD=${CONFIG_METHOD:-1}

# 强制安装选项，跳过现有Java检测和确认
# true = 强制安装，不询问用户
# false = 正常模式，检测现有Java并询问用户（默认）
FORCE_INSTALL=${FORCE_INSTALL:-false}

# 颜色定义和终端检查
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 检查终端是否支持颜色
check_color_support() {
    # 检查TERM变量和tty
    if [[ -t 1 ]] && [[ "${TERM:-}" != "dumb" ]] && command -v tput &> /dev/null && tput colors &> /dev/null; then
        local colors=$(tput colors 2>/dev/null || echo 0)
        if [[ $colors -ge 8 ]]; then
            return 0  # 支持颜色
        fi
    fi
    
    # 不支持颜色，清空颜色变量
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    NC=''
    return 1
}

# 日志函数
log() {
    local message="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo -e "${BLUE}${message}${NC}"
    # 安全写入日志，失败时静默忽略
    [[ -n "$LOG_FILE" ]] && echo "$message" >> "$LOG_FILE" 2>/dev/null
}

error() {
    local message="[ERROR] $1"
    echo -e "${RED}${message}${NC}"
    [[ -n "$LOG_FILE" ]] && echo "$message" >> "$LOG_FILE" 2>/dev/null
    exit 1
}

warning() {
    local message="[WARNING] $1"
    echo -e "${YELLOW}${message}${NC}"
    [[ -n "$LOG_FILE" ]] && echo "$message" >> "$LOG_FILE" 2>/dev/null
}

success() {
    local message="[SUCCESS] $1"
    echo -e "${GREEN}${message}${NC}"
    [[ -n "$LOG_FILE" ]] && echo "$message" >> "$LOG_FILE" 2>/dev/null
}

# 检查运行权限
check_permissions() {
    echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')] 检查运行权限...${NC}"
    
    if [[ $EUID -ne 0 ]]; then
        echo -e "${RED}[ERROR] 此脚本需要root权限运行。请使用 sudo $0${NC}"
        exit 1
    fi
    
    # 尝试创建日志文件，按优先级尝试不同位置
    local log_locations=(
        "/var/log/jdk_install.log"
        "/tmp/jdk_install_$(id -u).log"
        "$HOME/jdk_install.log"
        "/tmp/jdk_install_$(date +%s).log"
    )
    
    LOG_FILE=""
    for location in "${log_locations[@]}"; do
        if touch "$location" 2>/dev/null && [[ -w "$location" ]]; then
            LOG_FILE="$location"
            chmod 644 "$LOG_FILE" 2>/dev/null
            break
        fi
    done
    
    if [[ -n "$LOG_FILE" ]]; then
        echo -e "${GREEN}[SUCCESS] 日志文件: $LOG_FILE${NC}"
    else
        echo -e "${YELLOW}[WARNING] 无法创建日志文件，将只显示到终端${NC}"
    fi
}

# 检测现有Java环境
check_existing_java() {
    # 如果是强制安装模式，跳过检测
    if [[ "$FORCE_INSTALL" == "true" ]]; then
        log "强制安装模式，跳过现有Java环境检测"
        return 0
    fi
    
    log "检测现有Java环境..."
    
    local has_java=false
    local java_version=""
    local java_full_version=""
    local java_path=""
    local java_home_current=""
    
    # 检查是否有java命令
    if command -v java &> /dev/null; then
        has_java=true
        java_path=$(which java)
        java_version=$(java -version 2>&1 | head -n 1)
        java_full_version=$(java -version 2>&1)  # 获取完整版本信息
        log "发现Java命令: $java_path"
        log "当前版本: $java_version"
    fi
    
    # 检查JAVA_HOME环境变量
    if [[ -n "$JAVA_HOME" && -d "$JAVA_HOME" ]]; then
        java_home_current="$JAVA_HOME"
        log "发现JAVA_HOME: $java_home_current"
    fi
    
    if [[ "$has_java" == true ]] || [[ -n "$java_home_current" ]]; then
        echo ""
        echo "========================================="
        echo -e "${GREEN}检测到现有Java环境${NC}"
        echo "========================================="
        
        if [[ "$has_java" == true ]]; then
            echo "Java命令路径: $java_path"
            echo "当前Java版本: $java_version"
        fi
        
        if [[ -n "$java_home_current" ]]; then
            echo "当前JAVA_HOME: $java_home_current"
        fi
        
        # 检查是否已经是Amazon Corretto
        local is_corretto=false
        local is_same_version=false
        
        # 检查完整的java -version输出中是否包含"corretto"
        if echo "$java_full_version" | grep -qi "corretto"; then
            is_corretto=true
            echo ""
            echo -e "${GREEN}✓ 当前已安装Amazon Corretto JDK${NC}"
            
            # 检查版本号 - 在完整输出中查找21
            if echo "$java_full_version" | grep -q "21\."; then
                is_same_version=true
                echo -e "${GREEN}✓ 版本为JDK 21，与目标版本相同${NC}"
                echo ""
                echo "Amazon Corretto JDK 21 已正确安装并配置。"
                echo ""
                echo "如需重新安装，请使用以下命令:"
                echo "  FORCE_INSTALL=true sudo $0"
                echo ""
                success "检测完成，无需安装。"
                exit 0
            else
                echo -e "${YELLOW}⚠ 当前版本与目标版本(JDK 21)不同${NC}"
            fi
        else
            echo ""
            echo -e "${YELLOW}⚠ 当前Java不是Amazon Corretto${NC}"
        fi
        
        echo ""
        echo "继续安装将会:"
        echo "• 备份当前Java配置到: $BACKUP_DIR"
        echo "• 安装Amazon Corretto JDK 21到: $JDK_HOME"
        echo "• 更新环境变量指向新安装的JDK"
        echo ""
        
        # 根据情况给出不同的选项
        if [[ "$is_corretto" == true && "$is_same_version" != true ]]; then
            echo -e "${YELLOW}建议升级到Amazon Corretto JDK 21${NC}"
        elif [[ "$is_corretto" != true ]]; then
            echo -e "${YELLOW}建议切换到Amazon Corretto JDK 21${NC}"
        fi
        
        # 询问是否继续
        if [[ -t 0 ]]; then
            read -p "是否继续安装? [y/N，默认N]: " confirm
        else
            echo "检测到非交互式环境，使用默认选择: N (退出安装)"
            confirm="N"
        fi
        
        confirm=${confirm:-N}
        
        if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
            echo ""
            success "用户选择取消安装。"
            echo "如需强制安装，请使用: FORCE_INSTALL=true sudo $0"
            exit 0
        fi
        
        echo ""
        log "用户选择继续安装，将覆盖现有Java环境"
        
    else
        log "未检测到现有Java环境，可以直接安装"
        echo ""
        echo -e "${GREEN}✓ 未检测到现有Java环境${NC}"
        echo "系统准备就绪，可以安装Amazon Corretto JDK 21"
    fi
}

# 检查系统要求
check_system() {
    log "检查系统要求..."
    
    # 检查操作系统
    if [[ ! -f /etc/os-release ]]; then
        error "无法确定操作系统类型"
    fi
    
    # 检查架构
    ARCH=$(uname -m)
    if [[ "$ARCH" != "x86_64" ]]; then
        warning "检测到架构: $ARCH，此脚本针对x86_64优化"
    fi
    
    # 检查磁盘空间 (至少需要500MB)
    AVAILABLE_SPACE=$(df / | awk 'NR==2 {print $4}')
    REQUIRED_SPACE=512000  # 500MB in KB
    
    if [[ $AVAILABLE_SPACE -lt $REQUIRED_SPACE ]]; then
        error "磁盘空间不足。需要至少500MB空间，当前可用: $(($AVAILABLE_SPACE/1024))MB"
    fi
    
    success "系统检查通过"
}

# 显示安装开始信息
show_install_start() {
    echo ""
    echo "========================================="
    echo "   开始安装 Amazon Corretto JDK 21"
    echo "========================================="
    log "用户确认安装，开始安装流程..."
}

# 让用户选择配置方式
choose_config_method() {
    # 如果已经通过环境变量设置了，跳过选择
    if [[ -n "${CONFIG_METHOD+x}" && "${CONFIG_METHOD}" =~ ^[12]$ ]]; then
        log "使用预设的配置方式: $([[ $CONFIG_METHOD -eq 1 ]] && echo "独立配置文件" || echo "修改/etc/profile")"
        return 0
    fi
    
    echo ""
    echo "========================================="
    echo -e "${BLUE}选择Java环境变量配置方式${NC}"
    echo "========================================="
    echo ""
    echo -e "方式1: 创建独立配置文件 ${GREEN}(推荐)${NC}"
    echo "   - 文件位置: /etc/profile.d/java.sh"
    echo "   - 优点: 模块化管理，易于维护和卸载"
    echo "   - 符合现代Linux最佳实践"
    echo ""
    echo "方式2: 直接修改系统配置文件"
    echo "   - 文件位置: /etc/profile"
    echo "   - 优点: 传统方式，配置集中"
    echo "   - 需要手动编辑文件来卸载"
    echo ""
    
    while true; do
        read -p "请选择配置方式 [1/2，默认1]: " choice
        choice=${choice:-1}
        
        case $choice in
            1)
                CONFIG_METHOD=1
                success "选择: 独立配置文件(/etc/profile.d/java.sh)"
                break
                ;;
            2)
                CONFIG_METHOD=2
                success "选择: 修改系统配置文件(/etc/profile)"
                break
                ;;
            *)
                echo -e "${RED}无效选择，请输入1或2${NC}"
                ;;
        esac
    done
}

# 安装必要工具
install_dependencies() {
    log "检查并安装必要工具..."
    
    # 检查wget是否安装
    if ! command -v wget &> /dev/null; then
        log "安装wget..."
        if command -v apt-get &> /dev/null; then
            apt-get update && apt-get install -y wget
        elif command -v yum &> /dev/null; then
            yum install -y wget
        elif command -v dnf &> /dev/null; then
            dnf install -y wget
        else
            error "无法安装wget，请手动安装后重试"
        fi
    fi
    
    # 检查tar是否安装
    if ! command -v tar &> /dev/null; then
        error "tar命令未找到，请先安装tar"
    fi
    
    success "依赖检查完成"
}

# 备份现有Java配置
backup_existing_java() {
    log "备份现有Java配置..."
    
    mkdir -p "$BACKUP_DIR"
    
    # 备份环境变量配置
    for config_file in /etc/environment /etc/profile /etc/bash.bashrc ~/.bashrc ~/.profile; do
        if [[ -f "$config_file" ]] && grep -q "JAVA_HOME\|PATH.*java" "$config_file"; then
            cp "$config_file" "$BACKUP_DIR/$(basename $config_file).backup"
            log "已备份: $config_file"
        fi
    done
    
    # 记录当前Java版本
    if command -v java &> /dev/null; then
        java -version 2>&1 | head -n 3 > "$BACKUP_DIR/previous_java_version.txt"
        which java > "$BACKUP_DIR/previous_java_path.txt"
        log "已记录当前Java版本信息"
    fi
    
    success "备份完成，备份目录: $BACKUP_DIR"
}

# 清理临时文件
cleanup() {
    if [[ -n "$LOG_FILE" ]]; then
        echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')] 清理临时文件...${NC}"
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] 清理临时文件..." >> "$LOG_FILE" 2>/dev/null
    else
        echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')] 清理临时文件...${NC}"
    fi
    
    if [[ -d "$TEMP_DIR" ]]; then
        rm -rf "$TEMP_DIR"
    fi
}

# 陷阱函数，确保脚本退出时清理
trap cleanup EXIT

# 下载JDK
download_jdk() {
    log "开始下载Amazon Corretto JDK $JDK_VERSION..."
    
    mkdir -p "$TEMP_DIR"
    cd "$TEMP_DIR"
    
    # 下载文件
    if ! wget --progress=bar:force:noscroll --timeout=30 --tries=3 "$JDK_URL" -O "amazon-corretto-${JDK_VERSION}.tar.gz"; then
        error "下载失败，请检查网络连接"
    fi
    
    # 验证下载文件
    if [[ ! -f "amazon-corretto-${JDK_VERSION}.tar.gz" ]]; then
        error "下载的文件不存在"
    fi
    
    # 检查文件大小（应该大于50MB）
    FILE_SIZE=$(stat -f%z "amazon-corretto-${JDK_VERSION}.tar.gz" 2>/dev/null || stat -c%s "amazon-corretto-${JDK_VERSION}.tar.gz")
    if [[ $FILE_SIZE -lt 52428800 ]]; then  # 50MB
        error "下载的文件可能不完整，大小: $(($FILE_SIZE/1024/1024))MB"
    fi
    
    success "下载完成，文件大小: $(($FILE_SIZE/1024/1024))MB"
}

# 安装JDK
install_jdk() {
    log "开始安装JDK到 $INSTALL_DIR..."
    
    # 创建安装目录
    mkdir -p "$INSTALL_DIR"
    
    # 如果目标目录已存在，先备份
    if [[ -d "$JDK_HOME" ]]; then
        warning "发现现有安装目录，移动到备份目录..."
        mv "$JDK_HOME" "${JDK_HOME}_backup_$(date +%Y%m%d_%H%M%S)"
    fi
    
    # 解压文件
    cd "$TEMP_DIR"
    log "解压JDK文件..."
    if ! tar -xzf "amazon-corretto-${JDK_VERSION}.tar.gz" -C "$INSTALL_DIR"; then
        error "解压失败"
    fi
    
    # 查找解压后的目录并重命名
    EXTRACTED_DIR=$(find "$INSTALL_DIR" -maxdepth 1 -name "*corretto*" -type d | head -n 1)
    if [[ -z "$EXTRACTED_DIR" ]]; then
        error "找不到解压后的JDK目录"
    fi
    
    if [[ "$EXTRACTED_DIR" != "$JDK_HOME" ]]; then
        mv "$EXTRACTED_DIR" "$JDK_HOME"
    fi
    
    # 设置权限
    chown -R root:root "$JDK_HOME"
    chmod -R 755 "$JDK_HOME"
    
    success "JDK安装完成: $JDK_HOME"
}

# 配置环境变量
configure_environment() {
    log "配置Java环境变量..."
    
    # 方法选择：1=独立文件(推荐), 2=直接修改/etc/profile
    CONFIG_METHOD=${CONFIG_METHOD:-1}
    
    if [[ $CONFIG_METHOD -eq 1 ]]; then
        # 方法1：创建独立配置文件（推荐）
        log "使用独立配置文件方式..."
        cat > /etc/profile.d/java.sh << EOF
#!/bin/bash
# Amazon Corretto JDK Environment Configuration
# Generated by installation script on $(date)

export JAVA_HOME="$JDK_HOME"
export JRE_HOME="\$JAVA_HOME"
export PATH="\$JAVA_HOME/bin:\$PATH"
export CLASSPATH=".:\$JAVA_HOME/lib:\$JRE_HOME/lib:\$CLASSPATH"
EOF
        chmod +x /etc/profile.d/java.sh
        source /etc/profile.d/java.sh
        
    else
        # 方法2：直接修改/etc/profile
        log "直接修改/etc/profile..."
        
        # 备份原文件
        cp /etc/profile /etc/profile.backup.$(date +%Y%m%d_%H%M%S)
        
        # 检查是否已有Java配置，如有则删除
        sed -i '/# Java Environment - Amazon Corretto/,/# End Java Environment/d' /etc/profile
        
        # 添加新的Java配置
        cat >> /etc/profile << EOF

# Java Environment - Amazon Corretto
# Generated by installation script on $(date)
export JAVA_HOME="$JDK_HOME"
export JRE_HOME="\$JAVA_HOME"
export PATH="\$JAVA_HOME/bin:\$PATH"
export CLASSPATH=".:\$JAVA_HOME/lib:\$JRE_HOME/lib:\$CLASSPATH"
# End Java Environment
EOF
        source /etc/profile
    fi
    
    # 更新alternatives（如果系统支持）
    if command -v update-alternatives &> /dev/null; then
        log "配置系统alternatives..."
        update-alternatives --install /usr/bin/java java "$JDK_HOME/bin/java" 1
        update-alternatives --install /usr/bin/javac javac "$JDK_HOME/bin/javac" 1
        update-alternatives --install /usr/bin/jar jar "$JDK_HOME/bin/jar" 1
    fi
    
    success "环境变量配置完成"
}

# 验证安装
verify_installation() {
    log "验证Java安装..."
    
    # 重新加载环境变量
    if [[ $CONFIG_METHOD -eq 1 ]]; then
        source /etc/profile.d/java.sh
    else
        source /etc/profile
    fi
    
    # 检查JAVA_HOME
    if [[ -z "$JAVA_HOME" ]]; then
        error "JAVA_HOME未设置"
    fi
    
    if [[ ! -d "$JAVA_HOME" ]]; then
        error "JAVA_HOME目录不存在: $JAVA_HOME"
    fi
    
    # 检查java命令
    if ! command -v java &> /dev/null; then
        error "java命令未找到"
    fi
    
    # 获取Java版本信息
    JAVA_VERSION_OUTPUT=$(java -version 2>&1)
    
    echo "========================================="
    echo "Java安装验证结果:"
    echo "========================================="
    echo "JAVA_HOME: $JAVA_HOME"
    echo "Java可执行文件: $(which java)"
    echo "Java版本信息:"
    echo "$JAVA_VERSION_OUTPUT"
    echo "========================================="
    
    # 验证版本号
    if echo "$JAVA_VERSION_OUTPUT" | grep -q "Corretto"; then
        success "Amazon Corretto JDK 安装成功!"
    else
        warning "安装的可能不是Amazon Corretto JDK"
    fi
    
    # 简单的Java程序测试
    JAVA_TEST_FILE="$TEMP_DIR/HelloWorld.java"
    cat > "$JAVA_TEST_FILE" << 'EOF'
public class HelloWorld {
    public static void main(String[] args) {
        System.out.println("Java installation test successful!");
        System.out.println("Java version: " + System.getProperty("java.version"));
        System.out.println("Java vendor: " + System.getProperty("java.vendor"));
    }
}
EOF
    
    if javac "$JAVA_TEST_FILE" && java -cp "$TEMP_DIR" HelloWorld; then
        success "Java编译和运行测试通过"
    else
        error "Java编译或运行测试失败"
    fi
}

# 显示安装后信息
show_post_install_info() {
    echo ""
    echo "========================================="
    echo "安装完成!"
    echo "========================================="
    echo "JDK安装位置: $JDK_HOME"
    
    if [[ ${CONFIG_METHOD:-1} -eq 1 ]]; then
        echo "配置文件: /etc/profile.d/java.sh"
        echo ""
        echo "要在新终端中使用Java，请运行:"
        echo "source /etc/profile.d/java.sh"
        echo ""
        echo "卸载环境变量配置:"
        echo "sudo rm -f /etc/profile.d/java.sh"
    else
        echo "配置文件: /etc/profile (已修改)"
        echo "备份文件: /etc/profile.backup.*"
        echo ""
        echo "要在新终端中使用Java，请运行:"
        echo "source /etc/profile"
        echo ""
        echo "卸载环境变量配置:"
        echo "sudo sed -i '/# Java Environment - Amazon Corretto/,/# End Java Environment/d' /etc/profile"
    fi
    
    echo "备份目录: $BACKUP_DIR"
    [[ -n "$LOG_FILE" ]] && echo "安装日志: $LOG_FILE"
    echo ""
    echo "或者重新登录系统。"
    echo ""
    echo "完全卸载命令:"
    echo "sudo rm -rf $JDK_HOME"
    echo "sudo update-alternatives --remove java $JDK_HOME/bin/java"
    echo "========================================="
}

# 主函数
main() {
    # 第一阶段：检查系统和现有环境
    check_permissions
    check_system
    check_existing_java  # 如果已安装相同版本，这里会退出
    
    # 第二阶段：确定安装，显示安装信息
    show_install_start
    choose_config_method
    
    # 第三阶段：执行安装流程
    install_dependencies
    backup_existing_java
    download_jdk
    install_jdk
    configure_environment
    verify_installation
    show_post_install_info
    
    success "安装流程完成!"
}

# 脚本开始
# 初始化颜色支持
check_color_support

echo "========================================="
echo "   Amazon Corretto JDK 21 环境检查工具"
echo "========================================="
echo "正在检查系统环境和Java安装状态..."
if [[ "$FORCE_INSTALL" == "true" ]]; then
    echo -e "${YELLOW}[强制安装模式] 将跳过确认提示${NC}"
fi
echo ""

# 运行主函数
main