# OSM 地图服务部署架构与运行状态

本文使用 Mermaid 描述当前 Docker 部署。支持 Mermaid 的 Markdown 查看器可直接渲染架构图。

当前 26.04 栈同时应用 `docker-compose.runtime-mounts.yml`，字体、样式、网页和地图相关数据均在运行时从宿主目录挂载。

## Ubuntu 26.04 真实 OSM 栈

```mermaid
flowchart LR
    User["浏览器 / Leaflet"]
    Maps["maps/Baku.osm.pbf<br/>只读数据挂载"]
    Web["docker/index.html + docker/leaflet<br/>网页资源只读挂载"]
    Style[".osm-carto<br/>样式与字体 · 读写挂载"]
    Archives[".osm-carto/data/*.zip<br/>五个外部数据包 · 已预下载"]

    subgraph OSM26["Ubuntu 26.04 真实 OSM 栈 · 当前运行"]
        direction TB

        TS["osm-tileserver<br/>ngx-mod-tile:ubuntu26.04<br/>8097 → 8080 · healthy"]
        RD["osm-renderd<br/>ngx-mod-tile-renderd:ubuntu26.04<br/>renderd + Mapnik 4.2.1 · running"]
        Import["import<br/>osm2pgsql 2.2.0<br/>Exited 0 · 导入完成"]
        DB[("db<br/>PostgreSQL + PostGIS<br/>healthy")]

        Tiles[("data/osm/tiles<br/>metatile / PNG 缓存")]
        Socket[("data/osm/renderd-run<br/>Unix socket")]
        DBData[("data/osm/gisdb<br/>PostgreSQL 数据")]
    end

    User -->|"HTTP 8097"| TS
    Web --> TS
    Maps --> Import
    Style --> Import
    Archives -->|"file:// 离线导入"| Import
    Style --> RD
    DB -.->|"service_healthy"| Import
    Import -->|"OSM 数据导入"| DB
    Import ==>|"service_completed_successfully"| RD
    RD -->|"PostGIS SQL 查询"| DB
    DB --> DBData

    TS -->|"缓存命中读取"| Tiles
    RD -->|"渲染结果写入"| Tiles
    TS <-->|"渲染请求 /run/renderd/renderd.sock"| Socket
    RD <-->|"监听 socket"| Socket
```

### 请求流程

1. 浏览器通过 Leaflet 请求 `/tiles/{z}/{x}/{y}.png`。
2. `osm-tileserver` 先检查宿主 `data/osm/tiles/` 中的 metatile 缓存。
3. 缓存有效时直接返回 PNG。
4. 缓存缺失或过期时，通过 `data/osm/renderd-run/` 中的 Unix socket 请求 `osm-renderd`。
5. renderd 调用 Mapnik，并从 PostGIS 查询地理数据。
6. 渲染结果写入 `data/osm/tiles/`，再由 tileserver 返回给浏览器。

### 离线外部数据状态

`.osm-carto/data/` 中的五个 ZIP 已通过 `file://` 完成导入，`water_polygons`、`simplified_water_polygons`、`icesheet_polygons`、`icesheet_outlines` 和 `ne_110m_admin_0_boundary_lines_land` 表均已建立。导入前按 `docker/external-data.manifest` 逐个检查文件存在性和 SHA-256，全部匹配才选择离线源；`--cache` 保留原始 ZIP 供后续导入复用。宿主可运行 `docker/prepare-external-data.sh`，hash 匹配则跳过下载，不匹配才备份旧文件并重新下载。字体采用同样的 manifest 流程：`docker/prepare-fonts.sh` 首次为现有或新下载的字体建立 SHA-256 基线，后续仅处理缺失或不匹配项；`verify-fonts.sh` 在构建期检查完整的 104 项字体集合。镜像同时安装完整 APT 字体包，`prepare-system-fonts.sh` 在构建和启动时把 TTF/OTF/TTC 复制到 `.osm-carto/fonts`，当前共 2408 个文件且不会覆盖已有字体。renderd 当前保留完整外部样式。

## 访问入口

| 地图栈 | URL |
|---|---|
| Ubuntu 24.04 demo | http://localhost:8090/ |
| Ubuntu 24.04 真实 OSM | http://localhost:8091/ |
| Ubuntu 26.04 demo | http://localhost:8096/ |
| Ubuntu 26.04 真实 OSM | http://localhost:8097/ |

## 启动依赖关系

```mermaid
flowchart LR
    Base["ubuntu:26.04 基础镜像"] --> TileImage["ngx-mod-tile:ubuntu26.04"]
    Base --> RenderImage["ngx-mod-tile-renderd:ubuntu26.04"]
    PBF["maps/ 中的 PBF"] --> Import
    DB["db healthy"] --> Import["import Exited 0"]
    Import --> Render["osm-renderd running"]
    RenderImage --> Render
    Render --> Tile["osm-tileserver healthy :8097"]
    TileImage --> Tile
    Tile --> Browser["浏览器访问地图"]
```

## 运维边界

- PostgreSQL/PostGIS 使用独立服务镜像，不属于 Ubuntu 26.04 自定义镜像。
- Mapnik 是 renderd 的库，不单独运行容器。
- import 与 osm-renderd 复用同一镜像，但生命周期不同。
- demo 与真实 OSM 瓦片使用不同宿主目录或卷，避免占位瓦片污染真实地图。
- 当前运行时挂载模式将样式、字体、网页、数据库和瓦片保存在宿主目录；备份时直接包含 `.osm-carto/`、`docker/leaflet/`、`maps/` 和 `data/`。
- 停止服务可使用 `docker compose down`；不要在未备份时使用 `down -v` 或删除 `data/`，以免丢失数据库与瓦片缓存。
