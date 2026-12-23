-- Dân Cư Số 1.0.2.18. Dùng được trong giao dịch cập nhật cũ và khi khởi tạo mới.
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF DB_ID() <= 4 OR COL_LENGTH('dbo.HoGiaDinh','maHoKhau') IS NULL
  OR COL_LENGTH('dbo.DanhMucKhuVuc','idKhuVuc') IS NULL OR COL_LENGTH('dbo.ThanhVien','hoVaTen') IS NULL OR COL_LENGTH('dbo.TaiKhoan','IdTaiKhoan') IS NULL
  THROW 51001,N'Không xác định được CSDL Dân Cư Số.',1;
DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END;
IF @own=1 BEGIN TRANSACTION;
BEGIN TRY
DECLARE @rc int;
EXEC @rc=sys.sp_getapplock @Resource=N'DCS.Operations18',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=20000;
IF @rc<0 THROW 51002,N'Không lấy được khóa nâng cấp.',1;
IF OBJECT_ID('dbo.DcsTrash','U') IS NULL
 CREATE TABLE dbo.DcsTrash(
 Token uniqueidentifier NOT NULL PRIMARY KEY, Kind nvarchar(32) NOT NULL, ObjectId int NOT NULL,
 Title nvarchar(320) NOT NULL, Reason nvarchar(500) NULL, Actor nvarchar(128) NOT NULL, Removed datetime2 NOT NULL DEFAULT SYSDATETIME(),
 Restored datetime2 NULL, RestoredBy nvarchar(128) NULL);
IF OBJECT_ID('dbo.DcsAudit','U') IS NULL
BEGIN
 CREATE TABLE dbo.DcsAudit(
 Seq bigint IDENTITY PRIMARY KEY, Stamp datetime2 NOT NULL DEFAULT SYSDATETIME(),
 Actor nvarchar(128) NOT NULL, Entity sysname NOT NULL, Item nvarchar(100) NOT NULL,
 ActionName nvarchar(40) NOT NULL, BeforeRow nvarchar(max) NULL, AfterRow nvarchar(max) NULL, Token uniqueidentifier NULL);
 CREATE INDEX IX_DcsAudit_Token ON dbo.DcsAudit(Token,Seq) WHERE Token IS NOT NULL;
 CREATE INDEX IX_DcsAudit_Stamp ON dbo.DcsAudit(Stamp,Entity);
END;
IF OBJECT_ID('dbo.DcsScope','U') IS NULL
 CREATE TABLE dbo.DcsScope(UserId int PRIMARY KEY, Rights int NOT NULL, AllAreas bit NOT NULL, Revision uniqueidentifier NOT NULL,
 CONSTRAINT FK_DcsScope_Account FOREIGN KEY(UserId) REFERENCES dbo.TaiKhoan(IdTaiKhoan) ON DELETE CASCADE);
IF OBJECT_ID('dbo.DcsScopeArea','U') IS NULL
 CREATE TABLE dbo.DcsScopeArea(UserId int NOT NULL, AreaId int NOT NULL, PRIMARY KEY(UserId,AreaId),
 CONSTRAINT FK_DcsArea_Directory FOREIGN KEY(AreaId) REFERENCES dbo.DanhMucKhuVuc(idKhuVuc) ON DELETE CASCADE,
 CONSTRAINT FK_DcsArea_User FOREIGN KEY(UserId) REFERENCES dbo.DcsScope(UserId) ON DELETE CASCADE);
IF OBJECT_ID('dbo.DcsBackup','U') IS NULL
 CREATE TABLE dbo.DcsBackup(Id int NOT NULL PRIMARY KEY CHECK(Id=1), Enabled bit NOT NULL, MinuteOfDay int NOT NULL CHECK(MinuteOfDay BETWEEN 0 AND 1439),
 Folder nvarchar(500) NOT NULL, LastAttempt datetime2 NULL, LastSuccess datetime2 NULL, LastFile nvarchar(700) NULL, ErrorText nvarchar(1500) NULL);

-- Chỉ theo dõi các bảng nghiệp vụ liệt kê bên dưới. Không chép mật khẩu, cấu hình máy hay mã kích hoạt.
DECLARE @list TABLE(t sysname, k sysname, k2 sysname NULL);
INSERT @list VALUES
('PhienLuuTruDangHoatDong','Cccd',NULL),('HoGiaDinh','idHoGiaDinh',NULL),('ThanhVien','idThanhVien',NULL),
('ThuChi','IdThuChi',NULL),('ThuChiChienDich','IdChienDich',NULL),('ThuThue','IdThuThue',NULL),
('CoSoLuuTru','IdCoSoLuuTru',NULL),('KhachLuuTruCoSo','IdKhachLuuTru',NULL),
('LichSuLuuTru','idLichSuLuuTru',NULL),('NhatKyHoatDong','Id',NULL),
('ThanhVien_DoanThe','Id',NULL),('DangVien','IdDangVien',NULL),
('ThanhVien_DoiTuong','idThanhVien','idDoiTuong'),('ThanhVien_ChinhSach','idThanhVien','idChinhSach'),
('ThanhVien_KhuyetTat','idThanhVien','idKhuyetTat'),('ThongTinDatThueHo','IdHoGiaDinh',NULL),
('CauHinhThueHoNgoaiLe','IdHoGiaDinh','NamApDung'),('CauHinhThueKhuVuc','IdCauHinh',NULL),
('DanhMucChinhSach','IdChinhSach',NULL),('DanhMucKhuyetTat','IdKhuyetTat',NULL),
('DanhMucChucVuDoanThe','IdChucVu',NULL),('DanhMucKhuVuc','idKhuVuc',NULL),('DanhMucDoanThe','IdDoanThe',NULL),
('DanhMucQuanHe','IdQuanHe',NULL),('DanhMucHocVan','IdHocVan',NULL),
('DanhMucDanToc','IdDanToc',NULL),('DanhMucNgheNghiep','IdNgheNghiep',NULL),
('DanhMucDoiTuong','idDoiTuong',NULL),('DanhMucTonGiao','IdTonGiao',NULL),
('DanhMucMucDinhDanh','idMucDinhDanh',NULL),('DanhMucPhanLoaiHo','IdPhanLoaiHo',NULL);
DECLARE @t sysname,@k sysname,@k2 sysname,@sql nvarchar(max),@tr sysname;
WHILE EXISTS (SELECT 1 FROM @list)
BEGIN
 SELECT TOP(1) @t=t,@k=k,@k2=k2 FROM @list ORDER BY t;
 DELETE FROM @list WHERE t=@t;
 IF COL_LENGTH(N'dbo.'+@t,@k) IS NULL OR (@k2 IS NOT NULL AND COL_LENGTH(N'dbo.'+@t,@k2) IS NULL) CONTINUE;
 SET @tr='DcsAudit18_'+@t;
 SET @sql=CASE WHEN OBJECT_ID(N'dbo.'+@tr,'TR') IS NULL THEN N'CREATE' ELSE N'ALTER' END
 +N' TRIGGER dbo.'+QUOTENAME(@tr)+N' ON dbo.'+QUOTENAME(@t)+N' AFTER INSERT,UPDATE,DELETE AS
 BEGIN
 SET NOCOUNT ON;
 IF NOT EXISTS(SELECT 1 FROM inserted) AND NOT EXISTS(SELECT 1 FROM deleted) RETURN;
 DECLARE @token uniqueidentifier = TRY_CONVERT(uniqueidentifier,SUBSTRING(CONTEXT_INFO(),1,16));
 IF NOT EXISTS(SELECT 1 FROM dbo.DcsTrash WHERE Token=@token AND Restored IS NULL) SET @token=NULL;
 INSERT dbo.DcsAudit(Actor,Entity,Item,ActionName,BeforeRow,AfterRow,Token)
 SELECT CASE WHEN LEFT(APP_NAME(),4)=N''DCS|'' THEN SUBSTRING(APP_NAME(),5,124) ELSE ORIGINAL_LOGIN() END,
 N'''+@t+N''',CONVERT(nvarchar(50),COALESCE(i.'+QUOTENAME(@k)+',d.'+QUOTENAME(@k)+N'))'
 +CASE WHEN @k2 IS NULL THEN '' ELSE N'+N''/''+CONVERT(nvarchar(40),COALESCE(i.'+QUOTENAME(@k2)+',d.'+QUOTENAME(@k2)+N'))' END
 +N',CASE WHEN d.'+QUOTENAME(@k)+N' IS NULL THEN N''Thêm'' WHEN i.'+QUOTENAME(@k)+N' IS NULL THEN N''Xóa'' ELSE N''Sửa'' END,
 v.oldRow,v.newRow,@token
 FROM inserted i FULL JOIN deleted d ON i.'+QUOTENAME(@k)+'=d.'+QUOTENAME(@k)
 +CASE WHEN @k2 IS NULL THEN '' ELSE ' AND i.'+QUOTENAME(@k2)+'=d.'+QUOTENAME(@k2) END
 +N' CROSS APPLY(SELECT
 CASE WHEN d.'+QUOTENAME(@k)+N' IS NOT NULL THEN (SELECT d.* FOR XML RAW(''r''),BINARY BASE64) END,
 CASE WHEN i.'+QUOTENAME(@k)+N' IS NOT NULL THEN (SELECT i.* FOR XML RAW(''r''),BINARY BASE64) END) v(oldRow,newRow)
 WHERE v.oldRow IS NULL OR v.newRow IS NULL OR v.oldRow COLLATE Latin1_General_100_BIN2<>v.newRow;
 END;';
 EXEC sys.sp_executesql @sql;
END;
IF @own=1 COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
