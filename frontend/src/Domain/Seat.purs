module Domain.Seat
  ( Seat
  , SeatPeriod
  , SeatPeriodId
  , findSeatPeriod
  , displayName
  , podiumDirectionForPeriod
  , seatsForPeriod
  , deltaCol
  ) where

import Prelude
import Data.Array as Array
import Data.Maybe (Maybe)

type Seat
  = { row :: Int
    , col :: Int
    }

type SeatPeriodId
  = String

type SeatPeriod
  = { id :: SeatPeriodId
    , displayNameZhTw :: String
    , displayNameEn :: String
    , minRow :: Int
    , maxRow :: Int
    , minCol :: Int
    , maxCol :: Int
    , podiumDirection :: String
    , displayOrder :: Int
    }

findSeatPeriod :: Array SeatPeriod -> SeatPeriodId -> Maybe SeatPeriod
findSeatPeriod periods periodId =
  Array.find (\period -> period.id == periodId) periods

displayName :: SeatPeriod -> String
displayName = _.displayNameZhTw

podiumDirectionForPeriod :: SeatPeriod -> String
podiumDirectionForPeriod = _.podiumDirection

seatsForPeriod :: SeatPeriod -> Array Seat
seatsForPeriod period = do
  row <- Array.range period.minRow period.maxRow
  col <- Array.range period.minCol period.maxCol
  pure { row, col }

deltaCol :: SeatPeriod -> Int
deltaCol period = period.maxCol - period.minCol + 1
