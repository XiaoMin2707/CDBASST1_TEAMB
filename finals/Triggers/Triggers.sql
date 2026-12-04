-- Trigger 1
/* Purpose of Trigger 1: Sets the bike assigned to a new reservation to 'Not Available'
so that it cannot be reserved by anyone else, preventing double bookings. */

CREATE TRIGGER trigSetBikeNotAvailableReservation
ON BikeRental
AFTER INSERT
AS
BEGIN
    /* Stops SQL Server from sending "rows affected" messages for the statements in this
    trigger, which could be mistaken for the result of the CreateReservation SP. */
    SET NOCOUNT ON;

    -- Rejects any rental for a bike that is not available (also protects against inserts that bypass the SP)
    IF EXISTS (SELECT 1
               FROM inserted i INNER JOIN Motorbike m 
               ON m.bike_id = i.rent_bikeid
               WHERE m.bike_status <> 'Available')
    BEGIN
        PRINT ('Bike is not available for reservation')
        ROLLBACK TRANSACTION
    END

    ELSE
        UPDATE m
        SET    m.bike_status = 'Not Available'
        FROM   Motorbike m
        INNER JOIN inserted i ON m.bike_id = i.rent_bikeid;
END
GO

-- Trigger 2
/* Purpose of Trigger 2: When an open reservation is deleted, the bike is set back to
'Available' so that it can be reserved by other members. */

CREATE TRIGGER trigSetBikeAvailableCancellation
ON BikeRental
AFTER DELETE
AS
BEGIN
    /* Stops SQL Server from sending "rows affected" messages for the update in this
    trigger, which could be mistaken for the result of the DeleteReservation SP. */
    SET NOCOUNT ON;

    UPDATE m
    SET    m.bike_status = 'Available'
    FROM   Motorbike m
    INNER JOIN deleted d ON m.bike_id = d.rent_bikeid
    WHERE  d.rent_return_date = '2079-06-06';  -- only open reservations free the bike
END
GO

-- Trigger 3
/* Purpose of Trigger 3: Only reservations that have not been returned and have not started
can be deleted, so completed rental history is protected. This is enforced even for deletes
that bypass uspDeleteReservation. */

CREATE TRIGGER trigProtectRentalHistory
ON BikeRental
AFTER DELETE
AS
BEGIN
    -- Stops SQL Server from sending "rows affected" messages from this trigger.
    SET NOCOUNT ON;

    -- Rejects the delete if any deleted rental is already returned or has already started
    IF EXISTS (SELECT 1
               FROM deleted
               WHERE rent_return_date <> '2079-06-06'
                  OR rent_start_date <= GETDATE())
    BEGIN
        RAISERROR('Only reservations that have not started or been returned can be deleted.', 16, 1)
        ROLLBACK TRANSACTION
    END
END
GO
