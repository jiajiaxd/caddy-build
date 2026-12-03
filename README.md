# caddy-build

通过 GitHub Actions 自动构建并发布到 GHCR 的自定义 Caddy 镜像。

当前镜像基于官方 `caddy:builder` 使用 `xcaddy` 编译 Caddy，并在最终镜像中替换官方 `caddy:latest` 的 `/usr/bin/caddy`。

同时会把镜像中的 Caddy 二进制发布到 GitHub Release，方便不使用 Docker 的场景。

## 镜像地址

```text
ghcr.io/jiajiaxd/caddy-build
```

拉取最新镜像：

```bash
docker pull ghcr.io/jiajiaxd/caddy-build:latest
```

## 二进制下载

在 [Releases](https://github.com/jiajiaxd/caddy-build/releases) 页面下载对应架构的压缩包，二进制与同次发布的 Docker 镜像完全一致：

- `caddy_<版本>_linux_amd64.tar.gz`
- `caddy_<版本>_linux_arm64.tar.gz`
- `checksums.txt`：SHA-256 校验和

Release 标签格式为 `<Caddy 版本>-<构建日期>`，例如 `v2.11.7-20261006`。

```bash
gh release download --repo jiajiaxd/caddy-build \
  --pattern 'caddy_*_linux_amd64.tar.gz' --pattern checksums.txt
sha256sum -c --ignore-missing checksums.txt
tar -xzf caddy_*_linux_amd64.tar.gz
sudo install -m 755 caddy /usr/local/bin/caddy
```

## 已包含插件

- `github.com/caddy-dns/alidns`
- `github.com/caddy-dns/cloudflare`
- `github.com/caddy-dns/tencentcloud`
- `github.com/ueffel/caddy-brotli`

前三个插件为阿里云、Cloudflare 和腾讯云提供 DNS-01 ACME 验证。Brotli 插件为 HTTP 响应提供动态 `br` 压缩。

## 阿里云按域名授权

镜像对现有 `github.com/libdns/alidns v1.0.7` 应用 `patches/alidns-scoped-domain-info.patch`，将域名版本查询改为 `DescribeDomainInfo(DomainName)`，读取返回的 `DomainName` 和 `VersionCode`。不会调用列出账号所有域名的 `DescribeDomains`，也不在失败时退回该接口。免费版与企业版 TTL 判断保持不变。

因此无需额外授予 `alidns:DescribeDomains` 的账号级列表权限；凭据仍需具备目标域名的信息查询、记录查询、新增和删除权限。凭据在运行时通过环境变量传入，不放入构建参数、源码或镜像。

构建时从 Go module proxy 下载并校验固定版本源码，严格应用补丁，并执行不联网的 HTTP mock 回归测试：验证请求仅查询指定域名，正确识别免费/企业版本，并拒绝无权限、空响应或错误域名响应。补丁应用或测试失败会终止构建。其他上游测试会调用真实 DNS API，因此不在镜像构建中执行。

Caddy 和各插件仍按现有流程检查更新；底层 alidns 源码固定在上述补丁基线，升级该基线需同步审查补丁和回归测试。上游修复后可移除此补丁并恢复直接使用上游实现。

## 自动构建

仓库使用 `.github/workflows/build-caddy.yml` 自动构建并推送镜像到 GitHub Container Registry。

触发条件：

- 每天北京时间 04:00 定时检查
- 手动触发 `workflow_dispatch`

发布平台：

- `linux/amd64`
- `linux/arm64`

镜像标签：

- `latest`：最新构建
- `main`：`main` 分支构建
- `sha-*`：按提交 SHA 生成的镜像标签

每次运行会先查询 Caddy 和插件的最新版本，并与 GHCR 上 `latest` 镜像中 Caddy 二进制的 Go module 信息比较；同时检查 Dockerfile、补丁、构建脚本和 workflow 的内容指纹；只有模块版本和构建内容均未变化才跳过发布。有变化时会构建并推送镜像，再用 `scripts/package-release.sh` 从刚推送的镜像中取出各架构的二进制，打包后发布到 GitHub Release。

## 本地调试构建

```bash
docker build -t caddy-custom:latest .
```

## 验证插件

拉取镜像后可以查看 Caddy 版本和已加载模块：

```bash
docker run --rm ghcr.io/jiajiaxd/caddy-build:latest caddy version
docker run --rm ghcr.io/jiajiaxd/caddy-build:latest caddy list-modules | grep dns.providers
docker run --rm ghcr.io/jiajiaxd/caddy-build:latest caddy list-modules | grep -x http.encoders.br
```

如果是在本地调试构建，把镜像名替换为 `caddy-custom:latest` 即可。

预期输出中应包含：

```text
dns.providers.cloudflare
dns.providers.alidns
dns.providers.tencentcloud
http.encoders.br
```

## 运行示例

挂载本地 `Caddyfile` 和数据目录：

```bash
docker run -d \
  --name caddy \
  -p 80:80 \
  -p 443:443 \
  -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -v caddy_data:/data \
  -v caddy_config:/config \
  ghcr.io/jiajiaxd/caddy-build:latest
```

Brotli 压缩示例，在站点块中使用 `encode br zstd gzip` 启用 Brotli、Zstandard 和 gzip：

```caddyfile
example.com {
	encode br zstd gzip
	file_server
}
```

Cloudflare DNS-01 示例：

```caddyfile
example.com {
	tls {
		dns cloudflare {env.CLOUDFLARE_API_TOKEN}
	}

	respond "Hello from Caddy"
}
```

阿里云 DNS-01 示例：

```caddyfile
example.com {
	tls {
		dns alidns {
			access_key_id {env.ALICLOUD_ACCESS_KEY_ID}
			access_key_secret {env.ALICLOUD_ACCESS_KEY_SECRET}
		}
	}

	respond "Hello from Caddy"
}
```

腾讯云 DNS-01 示例：

```caddyfile
example.com {
	tls {
		dns tencentcloud {
			secret_id {env.TENCENTCLOUD_SECRET_ID}
			secret_key {env.TENCENTCLOUD_SECRET_KEY}
		}
	}

	respond "Hello from Caddy"
}
```

运行时通过环境变量传入密钥：

```bash
docker run -d \
  --name caddy \
  -p 80:80 \
  -p 443:443 \
  -e CLOUDFLARE_API_TOKEN="your-token" \
  -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -v caddy_data:/data \
  -v caddy_config:/config \
  ghcr.io/jiajiaxd/caddy-build:latest
```

## 添加插件

在 `Dockerfile` 的 `xcaddy build` 命令中继续追加 `--with` 参数即可：

```dockerfile
RUN xcaddy build \
    --with github.com/caddy-dns/cloudflare \
    --with github.com/caddy-dns/tencentcloud
```

修改后推送到 `main` 分支，再手动触发 workflow（或等待每日定时任务）即可构建并发布到 GHCR 和 GitHub Release。需要先本地验证时，可以使用 `docker build -t caddy-custom:latest .`。
