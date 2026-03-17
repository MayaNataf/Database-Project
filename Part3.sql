
---P1-Non-nested query---
SELECT UserEmail= U.Email, TotalSpent= SUM(IO.[Final Price])  
FROM dbo.USERS as U JOIN dbo.ORDERS as O ON U.Email = O.Email JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID
WHERE U.Type = 'business'
GROUP BY U.Email
HAVING SUM(IO.[Final Price]) > 2000
ORDER BY TotalSpent DESC

---P1-Non-nested query---
SELECT DISTINCT S.Email, U.Type, S.[Search DT]
FROM dbo.SEARCHES as S JOIN dbo.USERS as U ON S.Email = U.Email LEFT JOIN dbo.ORDERS as O ON S.Email = O.Email
WHERE O.OrderID IS NULL AND S.[Search DT] >= DATEADD(YEAR, -1, GETDATE())
ORDER BY S.[Search DT] DESC;

---P1-Nested query---
SELECT 
  OrdersByCountry.[Address-country],
  OrdersByCountry.TotalSpent
FROM (
  SELECT [Address-country],TotalSpent= SUM(IO.[Final Price])
  FROM dbo.ORDERS as O JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID
  GROUP BY [Address-country]
) AS OrdersByCountry
WHERE OrdersByCountry.TotalSpent > (
  SELECT AVG(TotalCountry.TotalSpent)
  FROM (
    SELECT [Address-country], TotalSpent= SUM(IO.[Final Price])
    FROM dbo.ORDERS as O JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID
    GROUP BY [Address-country]
  ) AS TotalCountry
)
ORDER BY OrdersByCountry.TotalSpent DESC;


---P1-Nested query---
SELECT OrderTotalsPerUser.Email, AvgOrderPerUser= AVG(OrderTotalsPerUser.TotalOrderAmount),
  CAST(
    AVG(OrderTotalsPerUser.TotalOrderAmount) * 100.0 /
    (
      SELECT AVG(UserTotals.TotalOrderAmount)
      FROM (
        SELECT O2.OrderID, SUM(IO2.[Final Price]) AS TotalOrderAmount
        FROM dbo.ORDERS as O2 JOIN dbo.ITEMORDERS as IO2 ON O2.OrderID = IO2.OrderID
        GROUP BY O2.OrderID
      ) AS UserTotals
    )
    AS DECIMAL(5,2)
  ) AS PercentFromGlobalAvg
FROM (
  SELECT O.Email, O.OrderID, SUM(IO.[Final Price]) AS TotalOrderAmount
  FROM dbo.ORDERS as O JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID
  GROUP BY O.Email, O.OrderID
) AS OrderTotalsPerUser
GROUP BY OrderTotalsPerUser.Email
ORDER BY PercentFromGlobalAvg DESC;

---P1-Query with a window function---
SELECT 
OrderYear= YEAR(O.OrderDT),
OrderMonth=  MONTH(O.OrderDT), 
MonthlyRevenue=  SUM(IO.[Final Price]), 
PrevYearRevenue = LAG(SUM(IO.[Final Price])) OVER (PARTITION BY MONTH(O.OrderDT) ORDER BY YEAR(O.OrderDT)),
RankInYear= RANK() OVER (PARTITION BY YEAR(O.OrderDT) ORDER BY SUM(IO.[Final Price]) DESC)
FROM dbo.ORDERS O
JOIN dbo.ITEMORDERS IO ON O.OrderID = IO.OrderID
GROUP BY YEAR(O.OrderDT), MONTH(O.OrderDT)
ORDER BY OrderMonth, OrderYear;

---P1-Query with a window function---
SELECT 
    CustomerEmail = O.Email,
    OrderID = O.OrderID,
    OrderDate = O.OrderDT,
    TotalOrderPrice = SUM(IO.[Final Price]),
    NextOrderDate = LEAD(O.OrderDT) OVER (PARTITION BY O.Email ORDER BY O.OrderDT),
    SpendingQuartile = NTILE(4) OVER (PARTITION BY O.Email ORDER BY SUM(IO.[Final Price]) DESC)
FROM dbo.ORDERS as O JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID
GROUP BY O.Email, O.OrderID, O.OrderDT
ORDER BY CustomerEmail, OrderDate;


---P1-Query with CTE---
WITH BusinessOrders AS (
  SELECT 
    U.Email,
    O.OrderID,
    O.OrderDT,
	OrderMonth= MONTH(O.OrderDT),
    OrderYear= YEAR(O.OrderDT)
  FROM dbo.USERS as U JOIN dbo.ORDERS as O ON U.Email = O.Email
  WHERE U.Type = 'business'
),

OrderTotals AS (
  SELECT 
    BO.Email,
    BO.OrderYear,
    BO.OrderMonth,
    MonthlyRevenue= SUM(IO.[Final Price])
  FROM BusinessOrders as BO JOIN dbo.ITEMORDERS as IO ON BO.OrderID = IO.OrderID
  GROUP BY BO.Email, BO.OrderYear, BO.OrderMonth
),

UserMonthlyStats AS (
  SELECT 
    OT.Email,
    ActiveMonths= COUNT(*),
    AvgMonthlyRevenue= AVG(OT.MonthlyRevenue)
  FROM OrderTotals OT
  GROUP BY OT.Email
),

TotalRevenue AS (
  SELECT 
  AllBusinessRevenue= SUM(MonthlyRevenue)
  FROM OrderTotals
)

SELECT 
  UMS.Email,
  UMS.ActiveMonths,
  UMS.AvgMonthlyRevenue,
  CAST(UMS.AvgMonthlyRevenue * 100.0 / NULLIF(TR.AllBusinessRevenue / NULLIF(COUNT(DISTINCT OT.Email), 0), 0) AS DECIMAL(5,2)) AS PercentFromGlobalAvg,
  NTILE(4) OVER (ORDER BY UMS.AvgMonthlyRevenue DESC) AS RankByRevenue
FROM UserMonthlyStats as UMS JOIN OrderTotals as OT ON UMS.Email = OT.Email CROSS JOIN TotalRevenue as TR
GROUP BY UMS.Email, UMS.ActiveMonths, UMS.AvgMonthlyRevenue, TR.AllBusinessRevenue
ORDER BY RankByRevenue;

---P2-VIEW---
CREATE VIEW VW_OrderTotals AS
SELECT 
    O.OrderID,
    O.Email,
    O.OrderDT,
	AmountItems=SUM(IO.Quantity),
    TotalOrderPrice= SUM(IO.[Final Price])
FROM dbo.ORDERS as O JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID
GROUP BY O.OrderID, O.Email, O.OrderDT;


SELECT * 
FROM VW_OrderTotals
ORDER BY TotalOrderPrice DESC;

SELECT MoreTHEN1000 = COUNT(*) 
FROM VW_OrderTotals 
WHERE TotalOrderPrice > 1000;


---P2-FUNCTION---
CREATE FUNCTION dbo.FN_TotalSpentByUser (@Email VARCHAR(50))
RETURNS MONEY
AS
BEGIN
    DECLARE @TotalSpent MONEY;

    SELECT @TotalSpent = SUM(TotalOrderPrice)
    FROM VW_OrderTotals
    WHERE Email = @Email;

    RETURN ISNULL(@TotalSpent, 0);
END;

SELECT TOP 10 
    Email, 
    TotalSpent= dbo.FN_TotalSpentByUser(Email) 
FROM dbo.USERS
GROUP BY Email
ORDER BY TotalSpent DESC;

---P2-FUNCTION---
CREATE FUNCTION dbo.FN_GetSizeOrdersByYear (@Year INT)
RETURNS TABLE
AS
RETURN
(
    SELECT 
        V.Size,
        TotalOrdered = SUM(IO.Quantity)
    FROM dbo.ORDERS as O JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID JOIN dbo.VERSIONS  as V ON IO.Version = V.Version
    WHERE YEAR(O.OrderDT) = @Year
    GROUP BY V.Size
);


SELECT * 
FROM dbo.FN_GetSizeOrdersByYear(2024)
ORDER BY TotalOrdered DESC;

---P2-TRIGGER---
ALTER TABLE USERS ADD LastOrderDate DATE NULL;
CREATE TRIGGER trg_UpdateLastOrderDate
ON ORDERS
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE U
    SET U.LastOrderDate = I.OrderDT
    FROM USERS as U JOIN INSERTED as I ON U.Email = I.Email
    WHERE I.OrderDT > ISNULL(U.LastOrderDate, '1900-01-01');
END;

INSERT INTO dbo.ORDERS (OrderID ,OrderDT,[Address-country],[Address-City],[Address-Street],[Address-Zipcode],CreditCard, Email )
VALUES (202,  '2025-06-11','Bulgaria','East Ericborough','Moss Drive','86140','204','acoombs2o@privacy.gov.au');

SELECT Email, LastOrderDate 
FROM USERS 
WHERE Email = 'acoombs2o@privacy.gov.au';

INSERT INTO dbo.ORDERS (OrderID ,OrderDT,[Address-country],[Address-City],[Address-Street],[Address-Zipcode],CreditCard, Email )
VALUES (204,  '2025-06-15','Bulgaria','East Ericborough','Moss Drive','86140','204','acoombs2o@privacy.gov.au');

SELECT Email, LastOrderDate 
FROM USERS 
WHERE Email = 'bmacmeanma5n@ask.com';

INSERT INTO dbo.ORDERS (OrderID ,OrderDT,[Address-country],[Address-City],[Address-Street],[Address-Zipcode],CreditCard, Email )
VALUES (205,  '2025-06-11','Israel','Beer Sheva','Rothschild Blvd','86140','182','bmacmeanma5n@ask.com');


---P2-SP---
ALTER TABLE USERS ADD CreditBalance MONEY DEFAULT 0;

CREATE PROCEDURE dbo.SP_UpdateUserCredits
    @Email VARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @TotalSpent MONEY;

    SELECT @TotalSpent = SUM(IO.Quantity * IO.[Final Price])
    FROM ORDERS as O JOIN ITEMORDERS as IO ON O.OrderID = IO.OrderID
    WHERE O.Email = @Email;

    UPDATE USERS  
    SET CreditBalance = ISNULL(@TotalSpent * 0.10, 0)
    WHERE Email = @Email;
END;

EXEC dbo.SP_UpdateUserCredits @Email = 'abillingham6y@home.pl';
SELECT *
FROM dbo.USERS
WHERE Email = 'aforstbg@vk.com'

SELECT *
FROM dbo.USERS
WHERE Email = 'abillingham6y@home.pl'

SELECT *
FROM dbo.USERS
WHERE Email = 'oclive2h@fastcompany.com'

EXEC dbo.SP_UpdateUserCredits @Email = 'oclive2h@fastcompany.com'

---P3-VIEW---
CREATE VIEW VW_PROODUCTS AS
SELECT 
    O.OrderID,
    O.Email,
   IO.ItemOrder,
   IO.Quantity,
   V.Color,
   V.size
    
FROM dbo.ORDERS as O JOIN dbo.ITEMORDERS as IO ON O.OrderID = IO.OrderID JOIN dbo.VERSIONS as v on v.Version = io.Version
GROUP BY O.OrderID, O.Email, IO.ItemOrder, IO.Quantity, V.Color,  V.size;

---PIVOT---
SELECT 
    Country,
    OrderYear,
    ISNULL([January], 0) AS January,
    ISNULL([February], 0) AS February,
    ISNULL([March], 0) AS March,
    ISNULL([April], 0) AS April,
    ISNULL([May], 0) AS May,
    ISNULL([June], 0) AS June,
    ISNULL([July], 0) AS July,
    ISNULL([August], 0) AS August,
    ISNULL([September], 0) AS September,
    ISNULL([October], 0) AS October,
    ISNULL([November], 0) AS November,
    ISNULL([December], 0) AS December
FROM (
    SELECT 
        [Address-country] AS Country,
        YEAR(OrderDT) AS OrderYear,
        DATENAME(MONTH, OrderDT) AS [Month],
        OrderID
    FROM dbo.ORDERS
    WHERE YEAR(OrderDT) IN (2023, 2024, 2025)
) AS SourceTable
PIVOT (
    COUNT(OrderID)
    FOR [Month] IN (
        [January], [February], [March], [April], [May], [June],
        [July], [August], [September], [October], [November], [December]
    )
) AS PivotTable
WHERE 
    ISNULL([January], 0) +
    ISNULL([February], 0) +
    ISNULL([March], 0) +
    ISNULL([April], 0) +
    ISNULL([May], 0) +
    ISNULL([June], 0) +
    ISNULL([July], 0) +
    ISNULL([August], 0) +
    ISNULL([September], 0) +
    ISNULL([October], 0) +
    ISNULL([November], 0) +
    ISNULL([December], 0) > 0
ORDER BY Country, OrderYear;


---Error Handling with TRY...CATCH---
CREATE PROCEDURE RegisterNewUser
    @Email VARCHAR(50),
    @Password VARCHAR(50),
    @Type NVARCHAR(100)
AS
BEGIN
    BEGIN TRY
        INSERT INTO dbo.USERS (Email, Password, Type)
        VALUES (@Email, @Password, @Type);

        SELECT 'Registration successful' AS Message;
    END TRY

    BEGIN CATCH
        IF ERROR_NUMBER() = 2627 
        BEGIN
            SELECT 'This email is already registered.' AS ErrorMessage;
        END
        ELSE
        BEGIN
            SELECT 
                ERROR_NUMBER() AS ErrorNumber,
                ERROR_MESSAGE() AS ErrorMessage;
        END
    END CATCH
END;

---Running the procedure when the email is valid---
EXEC RegisterNewUser 
    @Email = 'newuser1@example.com', 
    @Password = '12345678', 
    @Type = 'free account';


---Running the procedure when the email is in use in the system---
EXEC RegisterNewUser 
    @Email = 'newuser1@example.com', 
    @Password = 'abcdefgh', 
    @Type = 'free acocunt';




