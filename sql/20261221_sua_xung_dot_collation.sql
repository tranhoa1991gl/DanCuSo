-- Dân Cư Số 1.0.2.14. Gộp các sửa lỗi collation, không chạy lại các bước
-- xóa, tạo lại sổ lưu trú, thay trigger hoặc cập nhật hồ sơ của các bản cũ.
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF DB_ID() <= 4 OR COL_LENGTH(N'dbo.ThanhVien', N'hoVaTen') IS NULL
    OR COL_LENGTH(N'dbo.HoGiaDinh', N'diaChiChiTiet') IS NULL
    OR COL_LENGTH(N'dbo.DanhMucKhuVuc', N'tenKhuVuc') IS NULL
    THROW 51000, N'Hãy chọn đúng CSDL Dân Cư Số và kiểm tra quyền truy cập.', 1;

-- 20260831_luu_tru_advanced_controls.sql và 20260831_luu_tru_integrity_hardening.sql
-- cùng kiểm tra khách lưu trú. 20260904_dancuso_integrity_fix.sql kiểm tra thêm
-- người tạm trú. Chạy một lần, kể cả khi không có thủ tục nào cần sửa bên dưới.
-- Trùng CCCD chỉ là cảnh báo. Không sửa hồ sơ và vẫn tiếp tục vá các thủ tục.
-- Biên dịch riêng để bản cũ thiếu bảng hoặc cột lưu trú vẫn sửa được các thủ tục.
IF COL_LENGTH(N'dbo.ThanhVien', N'cccd') IS NOT NULL
    AND COL_LENGTH(N'dbo.KhachLuuTruCoSo', N'Cccd') IS NOT NULL
    AND COL_LENGTH(N'dbo.KhachLuuTruCoSo', N'DaXoa') IS NOT NULL
    AND COL_LENGTH(N'dbo.KhachLuuTruCoSo', N'NgayDiThucTe') IS NOT NULL
    AND (COL_LENGTH(N'dbo.ThanhVien', N'laKhachLuuTru') IS NOT NULL
         OR COL_LENGTH(N'dbo.ThanhVien', N'loaiCuTru') IS NOT NULL)
BEGIN
    DECLARE @checkStay nvarchar(max) = N'
        IF EXISTS (
            SELECT 1
            FROM dbo.ThanhVien tv
            INNER JOIN dbo.KhachLuuTruCoSo kh
                ON LTRIM(RTRIM(kh.cccd)) = LTRIM(RTRIM(tv.cccd)) COLLATE DATABASE_DEFAULT
            WHERE kh.DaXoa = 0 AND kh.NgayDiThucTe IS NULL
              AND NULLIF(LTRIM(RTRIM(tv.cccd)), '''') IS NOT NULL
              AND (' + CASE WHEN COL_LENGTH(N'dbo.ThanhVien', N'laKhachLuuTru') IS NOT NULL
                            THEN N'tv.laKhachLuuTru = 1' ELSE N'1 = 0' END
                      + CASE WHEN COL_LENGTH(N'dbo.ThanhVien', N'loaiCuTru') IS NOT NULL
                            THEN N' OR tv.loaiCuTru = N''Tạm trú''' ELSE N'' END + N')'
                      + CASE WHEN COL_LENGTH(N'dbo.ThanhVien', N'daMat') IS NOT NULL
                            THEN N' AND ISNULL(tv.daMat, 0) = 0' ELSE N'' END + N'
        )
            PRINT N''[DCS_CCCD_DUPLICATE] Cảnh báo trùng CCCD giữa hộ dân và cơ sở lưu trú. Vui lòng kiểm tra các lượt lưu trú chưa kết thúc.'';';
    EXEC sys.sp_executesql @checkStay;
END;

-- Fix_NhatKy_TraCuu.sql: áp dụng cả khi các cột hiện vẫn cùng collation.
-- Chỉ thay biểu thức trả về DoiTuongLienQuan, giữ nguyên bộ lọc và nhãn hiện có.
DECLARE @todo TABLE (id int PRIMARY KEY, procName sysname);
INSERT @todo
SELECT p.object_id, p.name FROM sys.procedures p
WHERE p.schema_id = SCHEMA_ID(N'dbo')
  AND p.name IN (N'HoGiaDinh_All', N'HoGiaDinh_SearchForPicker', N'ThanhVien_All',
                 N'ThanhVien_ByHoGiaDinh', N'NhatKy_BaoCaoThang', N'NhatKy_TraCuu')
  AND (EXISTS (SELECT 1 FROM sys.dm_exec_describe_first_result_set_for_object(p.object_id, 0)
               WHERE error_number IN (451, 468))
       OR (p.name = N'NhatKy_TraCuu'
           AND CHARINDEX(N'PROCEDURE [dbo].[NhatKy_TraCuu]', OBJECT_DEFINITION(p.object_id)) > 0
           AND CHARINDEX(N'END AS DoiTuongLienQuan', OBJECT_DEFINITION(p.object_id)) > 0));
IF NOT EXISTS (SELECT 1 FROM @todo) RETURN;

DECLARE @id int, @name sysname, @header nvarchar(256), @sql nvarchar(max), @new nvarchar(max);
DECLARE @ownTransaction bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
BEGIN TRY
    IF @ownTransaction = 1 BEGIN TRANSACTION;
    WHILE EXISTS (SELECT 1 FROM @todo)
    BEGIN
        SELECT TOP (1) @id = id, @name = procName FROM @todo ORDER BY id;
        SET @header = N'PROCEDURE [dbo].' + QUOTENAME(@name);
        SET @sql = REPLACE(OBJECT_DEFINITION(@id), N'CREATE ' + @header, N'ALTER ' + @header);
        IF @sql IS NULL OR CHARINDEX(N'ALTER ' + @header, @sql) = 0
            THROW 51001, N'Không đọc được thủ tục chuẩn. Đã dừng để giữ bản tùy chỉnh.', 1;

        IF @name IN (N'NhatKy_BaoCaoThang', N'NhatKy_TraCuu')
            SET @new = REPLACE(@sql, N'END AS DoiTuongLienQuan', N'END COLLATE DATABASE_DEFAULT AS DoiTuongLienQuan');
        ELSE
        BEGIN
            SET @new = REPLACE(@sql, N'h.diaChiChiTiet = tenKhuVuc', N'h.diaChiChiTiet COLLATE DATABASE_DEFAULT = tenKhuVuc');
            SET @new = REPLACE(@new, N'LTRIM(RTRIM(ISNULL(h.diaChiChiTiet, N''''))) = LTRIM(RTRIM(COALESCE(',
                                     N'LTRIM(RTRIM(ISNULL(h.diaChiChiTiet, N''''))) COLLATE DATABASE_DEFAULT = LTRIM(RTRIM(COALESCE(');
        END;
        IF @new = @sql
            THROW 51002, N'Không tìm thấy biểu thức cần sửa. Hãy kiểm tra thủ tục tùy chỉnh.', 1;
        EXEC sys.sp_executesql @new;
        IF EXISTS (SELECT 1 FROM sys.dm_exec_describe_first_result_set_for_object(@id, 0)
                   WHERE error_number IS NOT NULL)
            THROW 51003, N'Không xác nhận được kết quả sau khi sửa thủ tục.', 1;
        DELETE FROM @todo WHERE id = @id;
    END;
    IF @ownTransaction = 1 COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @ownTransaction = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
