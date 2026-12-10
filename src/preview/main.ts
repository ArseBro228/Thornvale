// Design preview of the unified map (not part of the game build). Open /preview.html in `npm run dev`.
import { mount } from 'svelte';
import Unified from './Unified.svelte';
import '../app.css';

mount(Unified, { target: document.getElementById('app')! });
