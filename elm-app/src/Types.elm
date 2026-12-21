module Types exposing (ImageConsent(..), Model, MonthGroup, Msg(..), SearchItem, ViewMode(..), ViewModel)

{-| Core types for the application

@docs ImageConsent, Model, MonthGroup, Msg, SearchItem, ViewMode, ViewModel

-}

import Browser
import Browser.Navigation
import Data exposing (AppItem)
import Http
import Lang exposing (Lang)
import RemoteData exposing (RemoteData)
import SiteSettings exposing (SiteSettings)
import Url


{-| View mode for displaying items
-}
type ViewMode
    = Full
    | Thumbnail


{-| User consent state for loading third-party external images.
-}
type ImageConsent
    = ConsentPending
    | ConsentAccepted
    | ConsentRejected


{-| Search item for client-side search
-}
type alias SearchItem =
    { id : String
    , title : String
    , description : String
    , source : String
    }


{-| The application model containing all feed items, generation timestamp, selected feed types, search text, and view mode
-}
type alias Model =
    { items : List AppItem
    , generatedAt : String
    , selectedFeedTypes : List Data.FeedType
    , searchText : String
    , viewMode : ViewMode
    , visibleGroups : List MonthGroup
    , isSidebarVisible : Bool
    , searchIndex : RemoteData Http.Error (List SearchItem)
    , searchedIds : List Int
    , scrollY : Float
    , navKey : Maybe Browser.Navigation.Key
    , lang : Lang
    , currentGroup : String
    , site : SiteSettings
    , contactEmail : String
    , imageConsent : ImageConsent
    }


{-| View model containing all fields needed for rendering, excluding navigation key
-}
type alias ViewModel =
    { items : List AppItem
    , generatedAt : String
    , selectedFeedTypes : List Data.FeedType
    , searchText : String
    , viewMode : ViewMode
    , visibleGroups : List MonthGroup
    , isSidebarVisible : Bool
    , searchIndex : RemoteData Http.Error (List SearchItem)
    , searchedIds : List Int
    , scrollY : Float
    , lang : Lang
    , currentGroup : String
    , site : SiteSettings
    , contactEmail : String
    , imageConsent : ImageConsent
    }


{-| A group of items for a specific month
-}
type alias MonthGroup =
    { monthLabel : String
    , monthId : String
    , items : List AppItem
    }


{-| Messages for the Elm Architecture update loop
-}
type Msg
    = NoOp
    | ToggleFeedType Data.FeedType
    | UpdateSearchText String
    | ApplySearch
    | ToggleViewMode ViewMode
    | SetImageConsent ImageConsent
    | ToggleSidebar
    | OnSearchIndexFetch (Result Http.Error (List SearchItem))
    | OnSearchResults (List Int)
    | ScrollY Float
    | ScrollToTop
    | NavigateToSection String
    | NavigateToGroup String
    | UrlRequested Browser.UrlRequest
    | UrlChanged Url.Url
