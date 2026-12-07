module Widget.OfflineSync
  ( Status
  , statusEmitter
  , requestSync
  , formatSnapshotTimestamp
  ) where

import Prelude

import Data.Maybe (Maybe(..))
import Effect (Effect)
import Halogen.Subscription as HS

type Status =
  { pendingCount :: Int
  , isOnline :: Boolean
  , isSyncing :: Boolean
  , lastError :: Maybe String
  , snapshotAt :: String
  }

foreign import subscribeOfflineStatus
  :: (Int -> Boolean -> Boolean -> String -> String -> Effect Unit)
  -> Effect (Effect Unit)

foreign import requestOfflineSync :: Effect Unit

foreign import formatSnapshotTimestamp :: String -> String

statusEmitter :: HS.Emitter Status
statusEmitter =
  HS.makeEmitter \notify ->
    subscribeOfflineStatus \pendingCount isOnline isSyncing lastError snapshotAt ->
      notify
        { pendingCount
        , isOnline
        , isSyncing
        , lastError: if lastError == "" then Nothing else Just lastError
        , snapshotAt
        }

requestSync :: Effect Unit
requestSync = requestOfflineSync
