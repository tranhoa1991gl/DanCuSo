-- Dân Cư Số. Dùng chung cho cập nhật trực tuyến và đăng nhập quản trị.
-- Chạy trên kết nối hiện tại, một batch. Không đổi CSDL, không thay tệp dữ liệu.
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;

IF DB_ID() <= 4 OR COL_LENGTH('dbo.TaiKhoan','IdTaiKhoan') IS NULL
 OR COL_LENGTH('dbo.HoGiaDinh','maHoKhau') IS NULL OR COL_LENGTH('dbo.HoGiaDinh','idHoGiaDinh') IS NULL
 OR COL_LENGTH('dbo.ThanhVien','idThanhVien') IS NULL OR COL_LENGTH('dbo.ThanhVien','idHoGiaDinh') IS NULL
 OR COL_LENGTH('dbo.ThanhVien','hoVaTen') IS NULL OR COL_LENGTH('dbo.ThanhVien','cccd') IS NULL
 OR COL_LENGTH('dbo.DanhMucKhuVuc','idKhuVuc') IS NULL OR COL_LENGTH('dbo.DanhMucKhuVuc','tenKhuVuc') IS NULL
 OR COL_LENGTH('dbo.ThanhVien_DoanThe','ChucVu') IS NULL OR COL_LENGTH('dbo.DanhMucDoanThe','IdDoanThe') IS NULL
 THROW 51200,N'Không nhận diện được CSDL Dân Cư Số. Kiểm tra kết nối và quyền đọc cấu trúc.',1;

DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END, @lock int;
BEGIN TRY
 IF @own=1 BEGIN TRANSACTION;
 EXEC @lock=sys.sp_getapplock @Resource=N'DanCuSo.SqlMigrations',
      @LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=30000;
 IF @lock<0 THROW 51201,N'Máy khác đang nâng cấp CSDL. Hãy thử lại sau.',1;

 -- Chỉ khởi tạo danh mục cho CSDL chưa có bảng. Không khôi phục các mục người dùng đã bỏ.
 DECLARE @newLevels bit=0, @newHistory bit=0, @newRegistry bit=0;
 IF OBJECT_ID('dbo.DanhMucMucDinhDanh','U') IS NULL
 BEGIN
    CREATE TABLE dbo.DanhMucMucDinhDanh(
        idMucDinhDanh int IDENTITY PRIMARY KEY, tenMucDinhDanh nvarchar(100) NOT NULL);
    SET @newLevels=1;
 END;
 IF OBJECT_ID('dbo.DanhMucDoiTuong','U') IS NULL
    CREATE TABLE dbo.DanhMucDoiTuong(
        idDoiTuong int IDENTITY PRIMARY KEY, tenDoiTuong nvarchar(150) NOT NULL,
        theoDoiCakv bit NOT NULL DEFAULT (0));
 IF OBJECT_ID('dbo.ThanhVien_DoiTuong','U') IS NULL
    CREATE TABLE dbo.ThanhVien_DoiTuong(
        idThanhVien int NOT NULL REFERENCES dbo.ThanhVien(idThanhVien) ON DELETE CASCADE,
        idDoiTuong int NOT NULL, PRIMARY KEY(idThanhVien,idDoiTuong));
 -- Phần liên kết tên chức vụ cũ dùng lại ChucVuDoanThe.sql của ứng dụng.
 IF OBJECT_ID('dbo.DanhMucChucVuDoanThe','U') IS NULL
    CREATE TABLE dbo.DanhMucChucVuDoanThe(
        IdChucVu int IDENTITY PRIMARY KEY, TenChucVu nvarchar(100) COLLATE Vietnamese_CI_AS NOT NULL UNIQUE,
        CHECK (LEN(LTRIM(RTRIM(TenChucVu)))>0));

 IF OBJECT_ID('dbo.CoSoLuuTru','U') IS NULL
 BEGIN
    CREATE TABLE dbo.CoSoLuuTru(
        IdCoSoLuuTru int IDENTITY PRIMARY KEY, TenCoSo nvarchar(150) NOT NULL, LoaiCoSo nvarchar(50) NOT NULL,
        ChuCoSo nvarchar(100) NULL, SoDienThoai varchar(20) NULL,
        IdKhuVuc int NULL REFERENCES dbo.DanhMucKhuVuc(idKhuVuc), DiaChi nvarchar(500) NULL, GhiChu nvarchar(500) NULL,
        DangHoatDong bit NOT NULL DEFAULT (1), NgayTao datetime NOT NULL DEFAULT GETDATE(),
        NgayCapNhat datetime NULL, DaXoa bit NOT NULL DEFAULT (0), NgayXoa datetime NULL);
    EXEC sys.sp_executesql N'
    CREATE INDEX IX_CoSoLuuTru_DaXoa_HoatDong ON dbo.CoSoLuuTru(DaXoa,DangHoatDong,TenCoSo);
    CREATE INDEX IX_CoSoLuuTru_KhuVuc ON dbo.CoSoLuuTru(IdKhuVuc,DangHoatDong);';
 END;
 IF OBJECT_ID('dbo.KhachLuuTruCoSo','U') IS NULL
 BEGIN
    CREATE TABLE dbo.KhachLuuTruCoSo(
        IdKhachLuuTru int IDENTITY PRIMARY KEY, IdCoSoLuuTru int NOT NULL REFERENCES dbo.CoSoLuuTru(IdCoSoLuuTru),
        HoVaTen nvarchar(100) NOT NULL, Cccd varchar(20) NULL, SoDienThoai varchar(20) NULL,
        DiaChiThuongTru nvarchar(500) NULL, NgayDen date NOT NULL, NgayDiDuKien date NULL, NgayDiThucTe date NULL,
        LyDo nvarchar(255) NULL, GhiChu nvarchar(500) NULL, NgayTao datetime NOT NULL DEFAULT GETDATE(),
        NgayCapNhat datetime NULL, DaXoa bit NOT NULL DEFAULT (0), NgayXoa datetime NULL,
        CONSTRAINT CK_KhachLuuTruCoSo_ThuTuNgay CHECK (NgayDiDuKien>=NgayDen AND NgayDiThucTe>=NgayDen));
    EXEC sys.sp_executesql N'
    CREATE INDEX IX_KhachLuuTruCoSo_CoSo_NgayDen ON dbo.KhachLuuTruCoSo(IdCoSoLuuTru,NgayDen DESC);
    CREATE INDEX IX_KhachLuuTruCoSo_HienTai ON dbo.KhachLuuTruCoSo(DaXoa,IdCoSoLuuTru,NgayDiThucTe,NgayDiDuKien);
    CREATE INDEX IX_KhachLuuTruCoSo_TrangThai ON dbo.KhachLuuTruCoSo(NgayDiThucTe,NgayDiDuKien);
    CREATE UNIQUE INDEX UX_KhachLuuTruCoSo_Cccd_DangLuuTru ON dbo.KhachLuuTruCoSo(Cccd)
        WHERE DaXoa=0 AND NgayDiThucTe IS NULL AND Cccd IS NOT NULL;';
 END;
 IF OBJECT_ID('dbo.LichSuLuuTru','U') IS NULL
 BEGIN
    CREATE TABLE dbo.LichSuLuuTru(
        idLichSuLuuTru int IDENTITY PRIMARY KEY, idThanhVien int NULL, idHoGiaDinh int NULL,
        hoVaTen nvarchar(100) NOT NULL, cccd varchar(20) NULL, maHoKhau varchar(50) NULL, tenChuHo nvarchar(100) NULL,
        diaChiLuuTru nvarchar(500) NULL, diaChiThuongTruGoc nvarchar(500) NULL,
        ngayDen date NOT NULL, ngayDiDuKien date NULL, ngayDiThucTe date NULL, lyDo nvarchar(255) NULL,
        ghiChu nvarchar(500) NULL, ngayTao datetime NOT NULL DEFAULT GETDATE(), ngayCapNhat datetime NULL,
        CONSTRAINT CK_LichSuLuuTru_ThuTuNgay CHECK (ngayDiDuKien>=ngayDen AND ngayDiThucTe>=ngayDen));
    EXEC sys.sp_executesql N'
    CREATE INDEX IX_LichSuLuuTru_Ho_NgayDen ON dbo.LichSuLuuTru(idHoGiaDinh,ngayDen DESC);
    CREATE INDEX IX_LichSuLuuTru_ThanhVien ON dbo.LichSuLuuTru(idThanhVien,ngayDiThucTe);
    CREATE INDEX IX_LichSuLuuTru_TrangThai_Ngay ON dbo.LichSuLuuTru(ngayDiThucTe,ngayDiDuKien,ngayDen DESC);
    CREATE UNIQUE INDEX UX_LichSuLuuTru_ThanhVien_DangMo ON dbo.LichSuLuuTru(idThanhVien)
        WHERE idThanhVien IS NOT NULL AND ngayDiThucTe IS NULL;';
    SET @newHistory=1;
 END;
 IF OBJECT_ID('dbo.NhatKyDieuChinhLuuTru','U') IS NULL
 BEGIN
    CREATE TABLE dbo.NhatKyDieuChinhLuuTru(
        IdNhatKyDieuChinh bigint IDENTITY PRIMARY KEY, Nguon nvarchar(30) NOT NULL,
        IdLichSuLuuTru int NULL, IdKhachLuuTru int NULL, HoVaTen nvarchar(150) NOT NULL, Cccd varchar(20) NULL,
        NgayDenCu date NOT NULL, NgayDenMoi date NOT NULL, NgayDiDuKienCu date NULL, NgayDiDuKienMoi date NULL,
        NgayDiThucTeCu date NULL, NgayDiThucTeMoi date NULL, GhiChuCu nvarchar(500) NULL, GhiChuMoi nvarchar(500) NULL,
        LyDoDieuChinh nvarchar(500) NOT NULL, NguoiDieuChinh nvarchar(150) NOT NULL,
        NgayDieuChinh datetime NOT NULL DEFAULT GETDATE(),
        CONSTRAINT CK_NhatKyDieuChinhLuuTru_ThamChieu CHECK (
            (Nguon=N'Hộ dân' AND IdLichSuLuuTru IS NOT NULL AND IdKhachLuuTru IS NULL) OR
            (Nguon=N'Cơ sở lưu trú' AND IdLichSuLuuTru IS NULL AND IdKhachLuuTru IS NOT NULL)),
        CONSTRAINT CK_NhatKyDieuChinhLuuTru_ThuTuNgay CHECK (NgayDiDuKienMoi>=NgayDenMoi AND NgayDiThucTeMoi>=NgayDenMoi));
    EXEC sys.sp_executesql N'
    CREATE INDEX IX_NhatKyDieuChinhLuuTru_Nguon_ThamChieu_Ngay
        ON dbo.NhatKyDieuChinhLuuTru(Nguon,IdLichSuLuuTru,IdKhachLuuTru,NgayDieuChinh DESC);';
 END;
 IF OBJECT_ID('dbo.PhienLuuTruDangHoatDong','U') IS NULL
 BEGIN
    CREATE TABLE dbo.PhienLuuTruDangHoatDong(
        Cccd varchar(20) PRIMARY KEY, Nguon nvarchar(30) NOT NULL, IdThanhVien int NULL, IdKhachLuuTru int NULL,
        NgayCapNhat datetime NOT NULL DEFAULT GETDATE(),
        CONSTRAINT CK_PhienLuuTruDangHoatDong_ThamChieu CHECK (
            (Nguon=N'Hộ dân' AND IdThanhVien IS NOT NULL AND IdKhachLuuTru IS NULL) OR
            (Nguon=N'Cơ sở lưu trú' AND IdThanhVien IS NULL AND IdKhachLuuTru IS NOT NULL)));
    EXEC sys.sp_executesql N'
    CREATE UNIQUE INDEX UX_PhienLuuTruDangHoatDong_IdThanhVien ON dbo.PhienLuuTruDangHoatDong(IdThanhVien)
        WHERE IdThanhVien IS NOT NULL;
    CREATE UNIQUE INDEX UX_PhienLuuTruDangHoatDong_IdKhachLuuTru ON dbo.PhienLuuTruDangHoatDong(IdKhachLuuTru)
        WHERE IdKhachLuuTru IS NOT NULL;';
    SET @newRegistry=1;
 END;

 -- Một số bản đã có bảng nhưng còn thiếu cột. Các tên và kiểu dưới đây đều là hằng của ứng dụng.
 -- Không suy đoán khóa hay trường bắt buộc bị mất trên bảng tùy biến.
 DECLARE @columns TABLE(t sysname, c sysname, definition nvarchar(100) NULL, PRIMARY KEY(t,c));
 INSERT @columns VALUES
 ('HoGiaDinh','loaiCuTru','nvarchar(20) NULL'),('HoGiaDinh','diaChiThuongTruGoc','nvarchar(500) NULL'),
 ('HoGiaDinh','ngayBatDauTamTru','date NULL'),('HoGiaDinh','ngayHetHanTamTru','date NULL'),
 ('ThanhVien','loaiCuTru','nvarchar(20) NULL'),('ThanhVien','diaChiThuongTruGoc','nvarchar(500) NULL'),
 ('ThanhVien','laTamTru','bit NULL DEFAULT (0)'),('ThanhVien','daMat','bit NULL DEFAULT (0)'),
 ('ThanhVien','ngayMat','date NULL'),('ThanhVien','laKhachLuuTru','bit NULL'),
 ('ThanhVien','ngayDenLuuTru','date NULL'),('ThanhVien','ngayDiDuKien','date NULL'),
 ('ThanhVien','lyDoLuuTru','nvarchar(255) NULL'),('ThanhVien','queQuan','nvarchar(255) NULL'),
 ('ThanhVien','dinhDanh','nvarchar(100) NULL'),('ThanhVien','idMucDinhDanh','int NULL'),
 ('ThanhVien_DoanThe','IdChucVu','int NULL'),('DanhMucChucVuDoanThe','IdChucVu',NULL),
 ('DanhMucChucVuDoanThe','TenChucVu',NULL),('DanhMucMucDinhDanh','idMucDinhDanh',NULL),
 ('DanhMucMucDinhDanh','tenMucDinhDanh',NULL),('DanhMucDoiTuong','idDoiTuong',NULL),
 ('DanhMucDoiTuong','tenDoiTuong',NULL),('DanhMucDoiTuong','theoDoiCakv','bit NOT NULL DEFAULT (0)'),
 ('ThanhVien_DoiTuong','idThanhVien',NULL),('ThanhVien_DoiTuong','idDoiTuong',NULL),
 ('CoSoLuuTru','IdCoSoLuuTru',NULL),('CoSoLuuTru','TenCoSo',NULL),('CoSoLuuTru','LoaiCoSo','nvarchar(50) NULL'),
 ('CoSoLuuTru','ChuCoSo','nvarchar(100) NULL'),('CoSoLuuTru','SoDienThoai','varchar(20) NULL'),
 ('CoSoLuuTru','IdKhuVuc','int NULL'),('CoSoLuuTru','DiaChi','nvarchar(500) NULL'),
 ('CoSoLuuTru','GhiChu','nvarchar(500) NULL'),('CoSoLuuTru','DangHoatDong','bit NOT NULL DEFAULT (1)'),
 ('CoSoLuuTru','NgayTao','datetime NULL DEFAULT GETDATE()'),('CoSoLuuTru','NgayCapNhat','datetime NULL'),
 ('CoSoLuuTru','DaXoa','bit NOT NULL DEFAULT (0)'),('CoSoLuuTru','NgayXoa','datetime NULL'),
 ('KhachLuuTruCoSo','IdKhachLuuTru',NULL),('KhachLuuTruCoSo','IdCoSoLuuTru',NULL),
 ('KhachLuuTruCoSo','HoVaTen',NULL),('KhachLuuTruCoSo','NgayDen',NULL),
 ('KhachLuuTruCoSo','Cccd','varchar(20) NULL'),('KhachLuuTruCoSo','SoDienThoai','varchar(20) NULL'),
 ('KhachLuuTruCoSo','DiaChiThuongTru','nvarchar(500) NULL'),('KhachLuuTruCoSo','NgayDiDuKien','date NULL'),
 ('KhachLuuTruCoSo','NgayDiThucTe','date NULL'),('KhachLuuTruCoSo','LyDo','nvarchar(255) NULL'),
 ('KhachLuuTruCoSo','GhiChu','nvarchar(500) NULL'),('KhachLuuTruCoSo','NgayTao','datetime NULL DEFAULT GETDATE()'),
 ('KhachLuuTruCoSo','NgayCapNhat','datetime NULL'),('KhachLuuTruCoSo','DaXoa','bit NOT NULL DEFAULT (0)'),
 ('KhachLuuTruCoSo','NgayXoa','datetime NULL'),
 ('LichSuLuuTru','idLichSuLuuTru',NULL),('LichSuLuuTru','hoVaTen',NULL),('LichSuLuuTru','ngayDen',NULL),
 ('LichSuLuuTru','idThanhVien','int NULL'),('LichSuLuuTru','idHoGiaDinh','int NULL'),
 ('LichSuLuuTru','cccd','varchar(20) NULL'),('LichSuLuuTru','maHoKhau','varchar(50) NULL'),
 ('LichSuLuuTru','tenChuHo','nvarchar(100) NULL'),('LichSuLuuTru','diaChiLuuTru','nvarchar(500) NULL'),
 ('LichSuLuuTru','diaChiThuongTruGoc','nvarchar(500) NULL'),('LichSuLuuTru','ngayDiDuKien','date NULL'),
 ('LichSuLuuTru','ngayDiThucTe','date NULL'),('LichSuLuuTru','lyDo','nvarchar(255) NULL'),
 ('LichSuLuuTru','ghiChu','nvarchar(500) NULL'),('LichSuLuuTru','ngayTao','datetime NULL DEFAULT GETDATE()'),
 ('LichSuLuuTru','ngayCapNhat','datetime NULL'),
 ('NhatKyDieuChinhLuuTru','IdNhatKyDieuChinh',NULL),('NhatKyDieuChinhLuuTru','Nguon',NULL),
 ('NhatKyDieuChinhLuuTru','IdLichSuLuuTru','int NULL'),('NhatKyDieuChinhLuuTru','IdKhachLuuTru','int NULL'),
 ('NhatKyDieuChinhLuuTru','HoVaTen',NULL),('NhatKyDieuChinhLuuTru','Cccd','varchar(20) NULL'),
 ('NhatKyDieuChinhLuuTru','NgayDenCu',NULL),('NhatKyDieuChinhLuuTru','NgayDenMoi',NULL),
 ('NhatKyDieuChinhLuuTru','NgayDiDuKienCu','date NULL'),('NhatKyDieuChinhLuuTru','NgayDiDuKienMoi','date NULL'),
 ('NhatKyDieuChinhLuuTru','NgayDiThucTeCu','date NULL'),('NhatKyDieuChinhLuuTru','NgayDiThucTeMoi','date NULL'),
 ('NhatKyDieuChinhLuuTru','GhiChuCu','nvarchar(500) NULL'),('NhatKyDieuChinhLuuTru','GhiChuMoi','nvarchar(500) NULL'),
 ('NhatKyDieuChinhLuuTru','LyDoDieuChinh',NULL),('NhatKyDieuChinhLuuTru','NguoiDieuChinh',NULL),
 ('NhatKyDieuChinhLuuTru','NgayDieuChinh','datetime NULL DEFAULT GETDATE()'),
 ('PhienLuuTruDangHoatDong','Cccd',NULL),('PhienLuuTruDangHoatDong','Nguon',NULL),
 ('PhienLuuTruDangHoatDong','IdThanhVien','int NULL'),('PhienLuuTruDangHoatDong','IdKhachLuuTru','int NULL'),
 ('PhienLuuTruDangHoatDong','NgayCapNhat','datetime NULL DEFAULT GETDATE()');

 DELETE FROM @columns WHERE COL_LENGTH(N'dbo.'+t,c) IS NOT NULL;
 DECLARE @table sysname, @column sysname, @definition nvarchar(100), @sql nvarchar(max);
 WHILE EXISTS(SELECT 1 FROM @columns)
 BEGIN
    SELECT TOP(1) @table=t,@column=c,@definition=definition FROM @columns ORDER BY definition,t,c;
    IF @definition IS NULL
    BEGIN
        SET @sql=N'Thiếu trường bắt buộc dbo.'+@table+N'.'+@column+N'. Hãy kiểm tra bản sao lưu và cấu trúc CSDL.';
        THROW 51202,@sql,1;
    END;
    SET @sql=N'ALTER TABLE dbo.'+QUOTENAME(@table)+N' ADD '+QUOTENAME(@column)+N' '+@definition+N';';
    EXEC sys.sp_executesql @sql;
    DELETE FROM @columns WHERE t=@table AND c=@column;
 END;

 -- Biên dịch riêng các câu lệnh dùng cột mới. Không tự gán lại mã đã có trên hồ sơ.
 IF @newLevels=1 EXEC sys.sp_executesql N'
    IF NOT EXISTS(SELECT 1 FROM dbo.ThanhVien WHERE idMucDinhDanh IS NOT NULL)
        INSERT dbo.DanhMucMucDinhDanh(tenMucDinhDanh) VALUES(N''Chưa định danh''),(N''Mức 1''),(N''Mức 2'');';

 -- Chỉ dựng lịch sử khi vừa tạo bảng trống và hồ sơ đang lưu trú có ngày đến hợp lệ.
 IF @newHistory=1 EXEC sys.sp_executesql N'
    INSERT dbo.LichSuLuuTru(idThanhVien,idHoGiaDinh,hoVaTen,cccd,maHoKhau,tenChuHo,diaChiLuuTru,
                            diaChiThuongTruGoc,ngayDen,ngayDiDuKien,lyDo)
    SELECT v.idThanhVien,v.idHoGiaDinh,v.hoVaTen,v.cccd,h.maHoKhau,h.tenChuHo,
           LTRIM(RTRIM(ISNULL(k.tenKhuVuc,N'''') COLLATE DATABASE_DEFAULT +
             CASE WHEN NULLIF(LTRIM(RTRIM(h.diaChiChiTiet)),N'''') IS NULL THEN N'''' ELSE N'' - ''+LTRIM(RTRIM(h.diaChiChiTiet)) END)),
           v.diaChiThuongTruGoc,v.ngayDenLuuTru,v.ngayDiDuKien,v.lyDoLuuTru
    FROM dbo.ThanhVien v WITH (HOLDLOCK)
    JOIN dbo.HoGiaDinh h ON h.idHoGiaDinh=v.idHoGiaDinh
    LEFT JOIN dbo.DanhMucKhuVuc k ON k.idKhuVuc=h.idKhuVuc
    WHERE ISNULL(v.daMat,0)=0 AND (v.laKhachLuuTru=1 OR v.loaiCuTru=N''Tạm trú'' OR v.laTamTru=1)
      AND v.ngayDenLuuTru IS NOT NULL AND (v.ngayDiDuKien IS NULL OR v.ngayDiDuKien>=v.ngayDenLuuTru);';

 -- Chỉ bổ sung phiên xác định được duy nhất. Giữ nguyên sổ cũ và mọi hồ sơ trùng.
 IF @newRegistry=1 OR OBJECT_ID('dbo.TR_ThanhVien_DongBoPhienLuuTru','TR') IS NULL
                   OR OBJECT_ID('dbo.TR_KhachLuuTruCoSo_DongBoPhienLuuTru','TR') IS NULL
 EXEC sys.sp_executesql N'
    DECLARE @active TABLE(cccd varchar(20) COLLATE DATABASE_DEFAULT, tv int, kh int);
    INSERT @active
    SELECT LTRIM(RTRIM(cccd)) COLLATE DATABASE_DEFAULT,idThanhVien,NULL
    FROM dbo.ThanhVien WITH (HOLDLOCK)
    WHERE ISNULL(daMat,0)=0 AND (laKhachLuuTru=1 OR loaiCuTru=N''Tạm trú'' OR laTamTru=1)
      AND NULLIF(LTRIM(RTRIM(cccd)),'''') IS NOT NULL
    UNION ALL
    SELECT LTRIM(RTRIM(Cccd)) COLLATE DATABASE_DEFAULT,NULL,IdKhachLuuTru
    FROM dbo.KhachLuuTruCoSo WITH (HOLDLOCK)
    WHERE DaXoa=0 AND NgayDiThucTe IS NULL AND NULLIF(LTRIM(RTRIM(Cccd)),'''') IS NOT NULL;

    IF EXISTS(SELECT 1 FROM @active GROUP BY cccd HAVING COUNT(*)>1)
        PRINT N''[DCS_CCCD_DUPLICATE] Có lượt lưu trú trùng CCCD. Đã giữ nguyên hồ sơ.'';
    INSERT dbo.PhienLuuTruDangHoatDong(Cccd,Nguon,IdThanhVien,IdKhachLuuTru)
    SELECT a.cccd,CASE WHEN a.tv IS NOT NULL THEN N''Hộ dân'' ELSE N''Cơ sở lưu trú'' END,a.tv,a.kh
    FROM (SELECT cccd,MAX(tv) tv,MAX(kh) kh FROM @active GROUP BY cccd HAVING COUNT(*)=1) a
    WHERE NOT EXISTS (SELECT 1 FROM dbo.PhienLuuTruDangHoatDong p WITH (UPDLOCK,HOLDLOCK)
        WHERE p.Cccd=a.cccd COLLATE DATABASE_DEFAULT OR p.IdThanhVien=a.tv OR p.IdKhachLuuTru=a.kh);';

 -- Chỉ tạo trigger còn thiếu. Khi chỉ sửa thông tin khác, giữ nguyên cả các phiên cũ trùng CCCD.
 IF OBJECT_ID('dbo.TR_ThanhVien_DongBoPhienLuuTru','TR') IS NULL
 EXEC sys.sp_executesql N'CREATE TRIGGER dbo.TR_ThanhVien_DongBoPhienLuuTru ON dbo.ThanhVien
 AFTER INSERT,UPDATE,DELETE AS
 BEGIN
    SET NOCOUNT ON;
    DELETE p FROM dbo.PhienLuuTruDangHoatDong p JOIN deleted d ON d.idThanhVien=p.IdThanhVien
    WHERE p.Nguon=N''Hộ dân'' AND NOT EXISTS (
        SELECT 1 FROM inserted i WHERE i.idThanhVien=d.idThanhVien AND ISNULL(i.daMat,0)=0
        AND (i.laKhachLuuTru=1 OR i.loaiCuTru=N''Tạm trú'' OR i.laTamTru=1) AND LTRIM(RTRIM(i.cccd)) COLLATE DATABASE_DEFAULT=p.Cccd);
    INSERT dbo.PhienLuuTruDangHoatDong(Cccd,Nguon,IdThanhVien,IdKhachLuuTru)
    SELECT LTRIM(RTRIM(i.cccd)),N''Hộ dân'',i.idThanhVien,NULL FROM inserted i
    WHERE ISNULL(i.daMat,0)=0 AND (i.laKhachLuuTru=1 OR i.loaiCuTru=N''Tạm trú'' OR i.laTamTru=1)
      AND NULLIF(LTRIM(RTRIM(i.cccd)),'''') IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM deleted d WHERE d.idThanhVien=i.idThanhVien AND ISNULL(d.daMat,0)=0
          AND (d.laKhachLuuTru=1 OR d.loaiCuTru=N''Tạm trú'' OR d.laTamTru=1) AND LTRIM(RTRIM(d.cccd))=LTRIM(RTRIM(i.cccd)));
 END;';
 IF OBJECT_ID('dbo.TR_KhachLuuTruCoSo_DongBoPhienLuuTru','TR') IS NULL
 EXEC sys.sp_executesql N'CREATE TRIGGER dbo.TR_KhachLuuTruCoSo_DongBoPhienLuuTru ON dbo.KhachLuuTruCoSo
 AFTER INSERT,UPDATE,DELETE AS
 BEGIN
    SET NOCOUNT ON;
    DELETE p FROM dbo.PhienLuuTruDangHoatDong p JOIN deleted d ON d.IdKhachLuuTru=p.IdKhachLuuTru
    WHERE p.Nguon=N''Cơ sở lưu trú'' AND NOT EXISTS (
        SELECT 1 FROM inserted i WHERE i.IdKhachLuuTru=d.IdKhachLuuTru AND i.DaXoa=0
        AND i.NgayDiThucTe IS NULL AND LTRIM(RTRIM(i.Cccd)) COLLATE DATABASE_DEFAULT=p.Cccd);
    INSERT dbo.PhienLuuTruDangHoatDong(Cccd,Nguon,IdThanhVien,IdKhachLuuTru)
    SELECT LTRIM(RTRIM(i.Cccd)),N''Cơ sở lưu trú'',NULL,i.IdKhachLuuTru FROM inserted i
    WHERE i.DaXoa=0 AND i.NgayDiThucTe IS NULL AND NULLIF(LTRIM(RTRIM(i.Cccd)),'''') IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM deleted d WHERE d.IdKhachLuuTru=i.IdKhachLuuTru AND d.DaXoa=0
          AND d.NgayDiThucTe IS NULL AND LTRIM(RTRIM(d.Cccd))=LTRIM(RTRIM(i.Cccd)));
 END;';
 IF @own=1 COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
