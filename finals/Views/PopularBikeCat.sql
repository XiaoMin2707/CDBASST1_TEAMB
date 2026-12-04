DROP VIEW IF EXISTS vwPopularBikeCategories;
GO

CREATE VIEW vwPopularBikeCategories
AS
SELECT
    c.cat_id,
    c.cat_engine_cc,
    c.cat_licence_class,
    c.cat_rental_rate,
    COUNT(DISTINCT CASE WHEN m.bike_status <> 'Retired'
                        THEN m.bike_id END)          AS total_bikes,
    COUNT(r.rent_id)                                 AS total_rentals,
    SUM(CASE WHEN r.rent_total_cost > 0
             THEN 1 ELSE 0 END)                      AS completed_rentals,
    ISNULL(SUM(r.rent_total_cost), 0)                AS total_revenue,
    CAST(COUNT(r.rent_id) * 1.0
         / NULLIF(COUNT(DISTINCT CASE WHEN m.bike_status <> 'Retired'
                                      THEN m.bike_id END), 0)
         AS DECIMAL(6,2))                            AS rentals_per_bike,
    DENSE_RANK() OVER (ORDER BY COUNT(r.rent_id) DESC) AS popularity_rank
FROM BikeCategory c
LEFT JOIN Motorbike m  ON m.bike_category = c.cat_id
LEFT JOIN BikeRental r ON r.rent_bikeid = m.bike_id
GROUP BY c.cat_id, c.cat_engine_cc, c.cat_licence_class, c.cat_rental_rate;
GO


/**  TESTS - vwPopularBikeCategories                             **/

-- TEST 1: View runs and shows every category
-- Expected: one row per category in BikeCategory, ranked
SELECT * FROM vwPopularBikeCategories ORDER BY popularity_rank;

SELECT (SELECT COUNT(*) FROM BikeCategory)            AS categories_in_table,
       (SELECT COUNT(*) FROM vwPopularBikeCategories) AS categories_in_view;
-- Expected: both numbers are the same


-- TEST 2: Cross-check counts with a separate manual query
-- Expected: the numbers match the view for every category that has rentals
SELECT m.bike_category,
       COUNT(r.rent_id)       AS manual_total_rentals,
       SUM(r.rent_total_cost) AS manual_total_revenue
FROM Motorbike m
JOIN BikeRental r ON r.rent_bikeid = m.bike_id
GROUP BY m.bike_category;
GO


/* TESTS 3-5 change data, so they run inside a transaction
   and are rolled back at the end */
BEGIN TRANSACTION;

-- TEST 3: New category with no bikes shows 0, not missing
-- Expected: ZZ row appears with total_bikes = 0,
--           total_rentals = 0, total_revenue = 0
INSERT INTO BikeCategory
    (cat_id, cat_engine_cc, cat_licence_class,
     cat_rental_rate, cat_distance_rate, cat_late_penalty_rate)
VALUES ('ZZ', 'Test 999cc', '2A', 50, 1, 10);

SELECT * FROM vwPopularBikeCategories WHERE cat_id = 'ZZ';


-- TEST 4: Retiring a bike removes it from total_bikes
--         but keeps its past rentals and revenue
-- Expected: total_bikes drops by 1,
--           total_rentals and total_revenue unchanged
DECLARE @bike CHAR(5), @cat CHAR(2);

SELECT TOP 1 @bike = m.bike_id, @cat = m.bike_category
FROM Motorbike m
WHERE m.bike_status <> 'Retired' AND m.bike_category IS NOT NULL
  AND EXISTS (SELECT * FROM BikeRental r WHERE r.rent_bikeid = m.bike_id)  -- bike with history
ORDER BY m.bike_id;

SELECT 'BEFORE' AS stage, cat_id, total_bikes, total_rentals, total_revenue
FROM vwPopularBikeCategories WHERE cat_id = @cat;

UPDATE Motorbike SET bike_status = 'Retired' WHERE bike_id = @bike;

SELECT 'AFTER' AS stage, cat_id, total_bikes, total_rentals, total_revenue
FROM vwPopularBikeCategories WHERE cat_id = @cat;


-- TEST 5: Ongoing rental (cost 0) adds to total_rentals
--         but NOT to completed_rentals or total_revenue
-- Expected: total_rentals +1, completed_rentals and
--           total_revenue unchanged
DECLARE @bike2 CHAR(5), @cat2 CHAR(2);

SELECT TOP 1 @bike2 = bike_id, @cat2 = bike_category
FROM Motorbike
WHERE bike_status = 'Available' AND bike_category IS NOT NULL
ORDER BY bike_id;

SELECT 'BEFORE' AS stage, cat_id, total_rentals, completed_rentals, total_revenue
FROM vwPopularBikeCategories WHERE cat_id = @cat2;

-- Future booking with the same placeholders as uspCreateReservation
INSERT INTO BikeRental
    (rent_start_date, rent_duration, rent_return_date,
     rent_extra_km, rent_total_cost, rent_memberid, rent_bikeid)
VALUES
    (DATEADD(HOUR, 9, CAST(DATEADD(DAY, 7, CAST(GETDATE() AS DATE)) AS SMALLDATETIME)),
     1, '2079-06-06', 0, 0, 'M00002', @bike2);

SELECT 'AFTER' AS stage, cat_id, total_rentals, completed_rentals, total_revenue
FROM vwPopularBikeCategories WHERE cat_id = @cat2;

-- Undo all test changes
ROLLBACK TRANSACTION;
GO

-- Confirm nothing was left behind
-- Expected: 0 rows
SELECT * FROM BikeCategory WHERE cat_id = 'ZZ';
GO