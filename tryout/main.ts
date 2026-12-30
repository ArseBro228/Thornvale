import '../src/app.css';
import { mount } from 'svelte';
import TryOut from './TryOut.svelte';
import { start } from './hero.svelte';

void start().then(() => mount(TryOut, { target: document.getElementById('app')! }), () => { document.getElementById('app')!.textContent = 'The tree did not load. Please reload the page.'; });
