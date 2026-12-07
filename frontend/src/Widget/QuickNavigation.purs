module Widget.QuickNavigation where

import Prelude

import Data.Maybe (Maybe(..))
import Effect.Aff.Class (class MonadAff)
import Halogen as H
import Halogen.HTML as HH
import Halogen.HTML.Events as HE
import Halogen.HTML.Properties as HP
import Widget.HomeMenu as HomeMenu
import Widget.OfflineSync as OfflineSync

type Slot id = forall query. H.Slot query Output id

type Slots :: Row Type
type Slots = ()

type State =
  { dismissed :: Boolean
  , showSyncDetails :: Boolean
  , offlineStatus :: OfflineSync.Status
  }

data Action
  = Initialize
  | Dismiss
  | Reset
  | OfflineStatusChanged OfflineSync.Status
  | ToggleSyncDetails

data Output = OutputUnit

component :: forall query input m. MonadAff m => H.Component query input Output m
component =
  H.mkComponent
    { initialState: \_ ->
        { dismissed: false
        , showSyncDetails: false
        , offlineStatus:
            { pendingCount: 0
            , isOnline: true
            , isSyncing: false
            , lastError: Nothing
            , snapshotAt: ""
            }
        }
    , render
    , eval:
        H.mkEval
          H.defaultEval
            { initialize = Just Initialize
            , handleAction = handleAction
            }
    }

render :: forall m. MonadAff m => State -> H.ComponentHTML Action Slots m
render state =
  HH.div_
    [ HH.nav
        [ HP.class_ (HH.ClassName (navigationClass state.dismissed))
        , HP.attr (HH.AttrName "aria-label") "快速頁面導覽"
        , HE.onClick \_ -> Dismiss
        , HE.onMouseEnter \_ -> Reset
        ]
        [ HH.a
            [ HP.class_ (HH.ClassName "quick-navigation-trigger")
            , HP.href "#/"
            , HP.attr (HH.AttrName "aria-label") "返回首頁並顯示快速導覽"
            ]
            [ HH.span [ HP.class_ (HH.ClassName "quick-navigation-icon") ] [ HH.text "⌂" ]
            , HH.span [ HP.class_ (HH.ClassName "quick-navigation-label") ] [ HH.text "首頁" ]
            ]
        , HH.div
            [ HP.class_ (HH.ClassName "quick-navigation-panel") ]
            [ HH.p_ [ HH.text "快速前往" ]
            , HomeMenu.view HomeMenu.Compact
            ]
        ]
    , if shouldShowSyncButton state.offlineStatus then
        HH.button
          [ HP.class_ (HH.ClassName (syncButtonClass state.offlineStatus))
          , HP.attr (HH.AttrName "aria-label") (syncButtonLabel state.offlineStatus)
          , HP.attr (HH.AttrName "title") (syncButtonLabel state.offlineStatus)
          , HP.disabled state.offlineStatus.isSyncing
          , HE.onClick \_ -> ToggleSyncDetails
          ]
          [ HH.span [ HP.class_ (HH.ClassName "offline-sync-icon") ]
              [ HH.text (if state.offlineStatus.isSyncing then "↻" else if state.offlineStatus.pendingCount > 0 then "!" else "⌁") ]
          , if state.offlineStatus.pendingCount > 0 then
              HH.span [ HP.class_ (HH.ClassName "offline-sync-count") ]
                [ HH.text (show state.offlineStatus.pendingCount) ]
            else HH.text ""
          ]
      else
        HH.text ""
    , if state.showSyncDetails && shouldShowSyncButton state.offlineStatus then
        HH.div
          [ HP.class_ (HH.ClassName "offline-sync-details")
          , HP.attr (HH.AttrName "role") "status"
          ]
          [ HH.p_ [ HH.text (syncDetailMessage state.offlineStatus) ]
          , case state.offlineStatus.lastError of
              Just message -> HH.p [ HP.class_ (HH.ClassName "offline-sync-error") ] [ HH.text message ]
              Nothing -> HH.text ""
          , if state.offlineStatus.snapshotAt /= "" then
              HH.p
                [ HP.class_ (HH.ClassName "offline-sync-snapshot") ]
                [ HH.text ("快照更新於 " <> OfflineSync.formatSnapshotTimestamp state.offlineStatus.snapshotAt) ]
            else
              HH.text ""
          ]
      else
        HH.text ""
    ]

navigationClass :: Boolean -> String
navigationClass dismissed =
  if dismissed then
    "quick-navigation quick-navigation-dismissed"
  else
    "quick-navigation"

handleAction
  :: forall m
   . MonadAff m
  => Action
  -> H.HalogenM State Action Slots Output m Unit
handleAction = case _ of
  Initialize ->
    void $ H.subscribe (OfflineStatusChanged <$> OfflineSync.statusEmitter)
  Dismiss -> H.modify_ _ { dismissed = true }
  Reset -> H.modify_ _ { dismissed = false }
  OfflineStatusChanged status -> H.modify_ _ { offlineStatus = status }
  ToggleSyncDetails -> do
    status <- H.gets _.offlineStatus
    H.modify_ \state -> state { showSyncDetails = not state.showSyncDetails }
    when status.isOnline
      $ H.liftEffect OfflineSync.requestSync

shouldShowSyncButton :: OfflineSync.Status -> Boolean
shouldShowSyncButton status =
  status.pendingCount > 0
    || not status.isOnline
    || status.isSyncing
    || status.lastError /= Nothing

syncButtonClass :: OfflineSync.Status -> String
syncButtonClass status =
  if status.pendingCount > 0 || status.lastError /= Nothing then
    "offline-sync-button offline-sync-pending"
  else
    "offline-sync-button offline-sync-disconnected"

syncButtonLabel :: OfflineSync.Status -> String
syncButtonLabel status = case status.lastError of
  Just message -> "同步失敗：" <> message
  Nothing ->
    if status.isSyncing then
      "正在同步待上傳資料"
    else if not status.isOnline then
      "目前離線；待同步 " <> show status.pendingCount <> " 筆"
    else if status.pendingCount > 0 then
      "有 " <> show status.pendingCount <> " 筆資料待同步，點擊重試"
    else
      "同步狀態"

syncDetailMessage :: OfflineSync.Status -> String
syncDetailMessage status =
  if status.isSyncing then
    "正在同步待上傳資料。"
  else if not status.isOnline then
    "目前離線；恢復連線後會自動同步。"
  else if status.pendingCount > 0 then
    "尚有 " <> show status.pendingCount <> " 筆資料待上傳。"
  else
    "所有資料都已同步。"
