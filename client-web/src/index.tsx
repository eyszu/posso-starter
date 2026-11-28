/* @refresh reload */
import { Route, Router } from "@solidjs/router";
import { render } from "solid-js/web";
import "@fontsource-variable/bricolage-grotesque";
import "@fontsource-variable/source-serif-4";
import "./styles.css";

import Layout from "./components/Layout";
import RequireAuth from "./components/RequireAuth";
import { AuthProvider } from "./lib/auth";
import Home from "./pages/Home";
import Login from "./pages/Login";
import NewPost from "./pages/NewPost";
import NotFound from "./pages/NotFound";
import PostPage from "./pages/PostPage";
import Register from "./pages/Register";

const root = document.getElementById("root");
if (!root) throw new Error("Missing #root element");

render(
  () => (
    <AuthProvider>
      <Router root={Layout}>
        <Route path="/" component={Home} />
        <Route path="/posts/:id" component={PostPage} />
        <Route path="/login" component={Login} />
        <Route path="/register" component={Register} />
        <Route
          path="/write"
          component={() => (
            <RequireAuth>
              <NewPost />
            </RequireAuth>
          )}
        />
        <Route path="*404" component={NotFound} />
      </Router>
    </AuthProvider>
  ),
  root,
);
